#!/bin/bash

set -euo pipefail

## Variables

PROJECT_NAME=$(basename "$PWD") ## PROJECT_NAME = parent directory
PROJECT_UID=$(id -u)
PROJECT_GID=$(id -g)
PROJECT_GROUPS=$({ id -G; stat -c %g /dev/dri/* /dev/kvm /dev/snd/* || true; } 2>/dev/null | tr ' ' '\n' | sort -un \
    | sed "/^0\?$/d; /^$PROJECT_GID$/d" | sed 's/.*/\\n\\1    - "&"/' | tr -d '\n') ## your groups and those of the GPU, KVM and sound devices, as group_add lines for composehack
MOODLE_VERSION=5.3.2
MOODLE_CS_VERSION=3.10.0
## MoodleHQ's image for developing Moodle: PHP with every extension Moodle uses, Apache, Composer and Node.js
MOODLE_IMAGE=moodlehq/moodle-php-apache:8.4@sha256:b2a3abb49f6912064fd3a167d90234850f3b54757bad63faedc86b374e036ed8

## Functions

autoload() {

    docker compose run --rm composer dump-autoload -o

}

clean() {

    if [[ ! project.sh -ef $0 ]]; then
        echo "clean removes the files of the current directory, so run it in the one of project.sh." >&2
        exit 1
    fi

    if [[ -f docker-compose.yml ]]; then
        docker compose --profile tools down -v --rmi all --remove-orphans
    fi

    find . -mindepth 1 -maxdepth 1 \
        | sed "
            /Dockerfile/d;
            /project.sh/d;
            /README.md/d;
        " \
        | xargs -I {} rm -rf {}

}

ports() {

    ## PORT_BASE=9000 publishes the services on 9000, 9001 and so on, and docker-compose.yml keeps it
    if [[ -f docker-compose.yml ]]; then
        local kept
        kept=$(sed -n 's/^## PORT_BASE=//p' docker-compose.yml)
        if [[ -n ${PORT_BASE:-} && $PORT_BASE != "$kept" ]]; then
            echo "docker-compose.yml was made with ${kept:+PORT_BASE=}${kept:-the default ports}, not with PORT_BASE=$PORT_BASE: change the ports in it, and the line at its top, or start over with ./project.sh clean." >&2
            exit 1
        fi
        PORT_BASE=$kept
    fi

    if [[ -z ${PORT_BASE:-} ]]; then
        SITE_PORT=80
        MYADMIN_PORT=8080
    elif [[ $PORT_BASE =~ ^[1-9][0-9]{3,4}$ ]] && ((PORT_BASE >= 1024 && PORT_BASE <= 65534)); then
        SITE_PORT=$PORT_BASE
        MYADMIN_PORT=$((PORT_BASE + 1))
    else
        echo "PORT_BASE must be a number from 1024 to 65534, not $PORT_BASE." >&2
        exit 1
    fi

    SITE_URL=http://localhost
    if [[ $SITE_PORT != 80 ]]; then
        SITE_URL=http://localhost:$SITE_PORT
    fi

}

compose() {

    ports

    if [[ ! -f docker-compose.yml ]]; then
        cat << EOF > docker-compose.yml
${PORT_BASE:+## PORT_BASE=$PORT_BASE
}services:
    composer:
        image: $MOODLE_IMAGE
        working_dir: /var/www/html
        volumes:
            - .:/var/www/html
        entrypoint: [ composer ]
        command: [ install ]
        environment:
            COMPOSER_HOME:          /tmp/composer
            COMPOSER_ROOT_VERSION:  $MOODLE_VERSION
        profiles: [ tools ]

    cron:
        image: $MOODLE_IMAGE
        working_dir: /var/www/html
        volumes:
            - .:/var/www/html
        ## the scheduled and ad hoc tasks of Moodle, run every minute as cron would
        entrypoint: [ php, admin/cli/cron.php, --keep-alive=59 ]
        restart: unless-stopped
        depends_on:
            moodle:
                condition: service_healthy

    database:
        image: mariadb:13.1.2-ubi
        volumes:
            - db_data:/var/lib/mysql
        environment:
            MARIADB_ROOT_PASSWORD:  $PROJECT_NAME
            MARIADB_DATABASE:       $PROJECT_NAME
            MARIADB_USER:           $PROJECT_NAME
            MARIADB_PASSWORD:       $PROJECT_NAME
        healthcheck:
            test: [ CMD, healthcheck.sh, --connect, --innodb_initialized ]
            interval: 5s
            timeout: 5s
            retries: 30

    ## the entrypoint of the image sets PHP and Apache up as root; Apache then
    ## serves the site as www-data, given the user and group of this directory
    moodle:
        image: $MOODLE_IMAGE
        command: [ bash, -c, "groupmod -o -g $PROJECT_GID www-data && usermod -o -u $PROJECT_UID www-data && exec apache2-foreground" ]
        volumes:
            - .:/var/www/html
        ports:
            - 127.0.0.1:$SITE_PORT:80
        environment:
            ## Moodle serves the site from public/; its code and moodledata/ stay out of reach
            APACHE_DOCUMENT_ROOT:   /var/www/html/public
        healthcheck:
            ## installed: the command line of Moodle reads its version from the database
            test: [ CMD, setpriv, --reuid=$PROJECT_UID, --regid=$PROJECT_GID, --clear-groups, php, admin/cli/cfg.php, --name=version ]
            interval: 5s
            timeout: 10s
            retries: 120
            start_period: 10m
        depends_on:
            database:
                condition: service_healthy

    myadmin:
        image: phpmyadmin/phpmyadmin:5.2.3
        environment:
            PMA_HOST:               database
            PMA_PORT:               3306
            MYSQL_ROOT_PASSWORD:    $PROJECT_NAME
        ports:
            - 127.0.0.1:$MYADMIN_PORT:80
        depends_on:
            - database

    phpunit:
        image: $MOODLE_IMAGE
        working_dir: /var/www/html
        volumes:
            - .:/var/www/html
        ## the first run installs Moodle's test site, with phpu_ tables and phpunitdata/
        entrypoint:
            - sh
            - -c
            - |
                php public/admin/tool/phpunit/cli/util.php --diag > /dev/null || php public/admin/tool/phpunit/cli/init.php
                exec vendor/bin/phpunit "\$\$@"
            - phpunit
        depends_on:
            database:
                condition: service_healthy
        profiles: [ tools ]

volumes:
    db_data:
EOF
    fi

}

composehack() {

    if ! grep -q "user\:" "docker-compose.yml"; then
        echo "Adding user configuration line to docker-compose.yml for GNU/Linux users."
        sed -i "/working_dir\:/{s@^\( \+\)@\1user\: $PROJECT_UID\:$PROJECT_GID${PROJECT_GROUPS:+\n\1group_add\:$PROJECT_GROUPS}\n\1@}" docker-compose.yml
    fi

}

config() {

    ## the PHPUnit settings use a database table prefix and a data folder of their own
    if [[ ! -f config.php ]]; then
        cat << EOF > config.php
<?php  // Moodle configuration file

unset(\$CFG);
global \$CFG;
\$CFG = new stdClass();

\$CFG->dbtype    = 'mariadb';
\$CFG->dblibrary = 'native';
\$CFG->dbhost    = 'database';
\$CFG->dbname    = '$PROJECT_NAME';
\$CFG->dbuser    = '$PROJECT_NAME';
\$CFG->dbpass    = '$PROJECT_NAME';
\$CFG->prefix    = 'mdl_';
\$CFG->dboptions = ['dbcollation' => 'utf8mb4_unicode_ci'];

\$CFG->wwwroot   = '$SITE_URL';
\$CFG->dataroot  = '/var/www/html/moodledata';
\$CFG->admin     = 'admin';
\$CFG->routerconfigured = false;

\$CFG->directorypermissions = 02777;

\$CFG->phpunit_prefix   = 'phpu_';
\$CFG->phpunit_dataroot = '/var/www/html/phpunitdata';

// development: show every message, do not cache the theme and the JavaScript,
\$CFG->debug = (E_ALL);
\$CFG->debugdisplay = 1;
\$CFG->cachejs = false;
\$CFG->themedesignermode = true;
// and never send an email
\$CFG->noemailever = true;

require_once(__DIR__ . '/lib/setup.php');

// There is no php closing tag in this file,
// it is intentional because it prevents trailing whitespace problems!
EOF
    fi

}

gitignore() {

    ## Moodle has its own .gitignore, with config.php, vendor/ and node_modules/
    if ! grep -qx "## $PROJECT_NAME" .gitignore 2> /dev/null; then
        cat << EOF >> .gitignore

## $PROJECT_NAME

/docker-compose.yml
/moodledata
/phpunitdata
/.phpunit.cache
EOF
    fi

}

installed() {

    docker compose exec -T -u "$PROJECT_UID:$PROJECT_GID" moodle php admin/cli/cfg.php --name=version > /dev/null 2>&1

}

start() {

    compose

    if [[ "$OSTYPE" == "linux-gnu"* ]]; then

        composehack

    fi

    if [[ ! -f composer.json ]]; then

        ## composer create-project needs an empty directory
        rm -rf moodle
        docker compose run --rm composer create-project \
            --no-install --no-interaction moodle/moodle moodle "$MOODLE_VERSION"
        ## the README.md of this environment stays
        cp -a --update=none moodle/. .
        rm -rf moodle

        docker compose run --rm composer config \
            allow-plugins.dealerdirect/phpcodesniffer-composer-installer true
        docker compose run --rm composer require --dev \
            "moodlehq/moodle-cs:$MOODLE_CS_VERSION"

    else

        docker compose run --rm composer install

    fi

    gitignore
    config
    mkdir -p moodledata phpunitdata

    docker compose up -d database moodle myadmin

    ## the site is empty until Moodle installs its tables
    if ! installed; then
        echo "Installing Moodle into the database, which takes a few minutes."
        docker compose exec -T -u "$PROJECT_UID:$PROJECT_GID" moodle php admin/cli/install_database.php \
            --agree-license \
            --lang=en \
            --fullname="$PROJECT_NAME" \
            --shortname="$PROJECT_NAME" \
            --summary="$PROJECT_NAME" \
            --adminuser="$PROJECT_NAME" \
            --adminpass="$PROJECT_NAME" \
            --adminemail=foo@bar.com \
            --supportemail=foo@bar.com
    fi

    docker compose up -d && \
    echo "Site: $SITE_URL  ($PROJECT_NAME / $PROJECT_NAME)  phpMyAdmin: http://localhost:$MYADMIN_PORT"

}

if ! declare -F "${1:-}" > /dev/null; then
    echo "Usage: $0 {start|clean|autoload}" >&2
    exit 1
fi

"$1" "${@:2}"
