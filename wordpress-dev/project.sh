#!/bin/bash

set -euo pipefail

## Variables

PROJECT_NAME=$(basename "$PWD") ## PROJECT_NAME = parent directory
PROJECT_UID=$(id -u)
PROJECT_GID=$(id -g)
PROJECT_GROUPS=$({ id -G; stat -c %g /dev/dri/* /dev/kvm /dev/snd/* || true; } 2>/dev/null | tr ' ' '\n' | sort -un \
    | sed "/^0\?$/d; /^$PROJECT_GID$/d" | sed 's/.*/\\n\\1    - "&"/' | tr -d '\n') ## your groups and those of the GPU, KVM and sound devices, as group_add lines for composehack
PHP_VERSION=8.6.0
WORDPRESS_VERSION=7.2.0
WPCLI_VERSION=3.0.1
YARN_VERSION=4.19.0

## Functions

autoload() {

    docker compose run --rm composer dump-autoload -o

}

generated() {

    find . -mindepth 1 -maxdepth 1 \
        | sed "
            /Dockerfile/d;
            /project.sh/d;
            /README.md/d;
        "

}

confirm() {

    if [[ ! project.sh -ef $0 ]]; then
        echo "clean removes the files of the current directory, so run it in the one of project.sh." >&2
        return 1
    fi

    [[ $1 == --force ]] && return

    echo "clean removes the containers, images and volumes (with the databases) of this environment,"
    echo "and these files in $PWD:"
    generated | sort

    if [[ ! -t 0 ]]; then
        echo "Nothing removed: run ./project.sh clean --force to remove them without being asked." >&2
        return 1
    fi

    read -r -p "Type yes to remove them: "
    [[ $REPLY == yes ]] || { echo "Nothing removed." >&2; return 1; }

}

clean() {

    confirm "${1:-}" || exit 1

    if [[ -f docker-compose.yml ]]; then
        docker compose --profile tools down -v --rmi all --remove-orphans
    fi

    generated | xargs -I {} rm -rf {}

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
        image: composer:2.11.3
        command: [ composer, install ]
        volumes:
            - .:/app
        environment:
            - COMPOSER_CACHE_DIR=/var/cache/composer
        profiles: [ tools ]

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

    node:
        image: aljazmc/node-alpine:26.13.1
        working_dir: "$PWD"
        volumes:
            - .:$PWD
        environment:
            HOME:       "$PWD"
            NODE_ENV:   development
            PATH:       "$PWD/.yarn/bin:$PWD/node_modules/.bin:\$PATH"
        network_mode: host
        profiles: [ tools ]

    php:
        image: wordpress:cli-$WPCLI_VERSION-php${PHP_VERSION%.*}
        working_dir: "$PWD"
        volumes:
            - .:$PWD
        profiles: [ tools ]

    phpdoc:
        image: phpdoc/phpdoc:3.10.0
        volumes:
            - .:/data
        profiles: [ tools ]

    phpunit:
        image: wordpress:cli-$WPCLI_VERSION-php${PHP_VERSION%.*}
        working_dir: "$PWD"
        volumes:
            - .:$PWD
        entrypoint: vendor/bin/phpunit
        profiles: [ tools ]

    phpunit-watcher:
        image: wordpress:cli-$WPCLI_VERSION-php${PHP_VERSION%.*}
        working_dir: "$PWD"
        volumes:
            - .:$PWD
        entrypoint: vendor/bin/phpunit-watcher
        profiles: [ tools ]

    wordpress:
        image: wordpress:$WORDPRESS_VERSION-php${PHP_VERSION%.*}-apache
        volumes:
            - .:/var/www/html/
        ports:
            - 127.0.0.1:$SITE_PORT:80
${PORT_BASE:+        ## WordPress calls itself by its URL, so Apache listens on that port too
        configs:
            - source: listen
              target: /etc/apache2/conf-enabled/zz-listen.conf
}        healthcheck:
            ## the entrypoint writes wp-config.php after copying WordPress
            test: [ CMD, test, -f, /var/www/html/wp-config.php ]
            interval: 2s
            timeout: 5s
            retries: 60
        depends_on:
            database:
                condition: service_healthy
        environment:
            WORDPRESS_DB_HOST:      database
            WORDPRESS_DB_USER:      $PROJECT_NAME
            WORDPRESS_DB_PASSWORD:  $PROJECT_NAME
            WORDPRESS_DB_NAME:      $PROJECT_NAME

    wpcli:
        image: wordpress:cli-$WPCLI_VERSION-php${PHP_VERSION%.*}
        command: /bin/sh -c ' \
            wp core install \
            --path="/var/www/html" \
            --url="$SITE_URL" \
            --title="$PROJECT_NAME" \
            --admin_user="$PROJECT_NAME" \
            --admin_password="$PROJECT_NAME" \
            --admin_email=foo@bar.com \
            --skip-email; '
        volumes_from:
            - wordpress
        depends_on:
            wordpress:
                condition: service_healthy
        environment:
            WORDPRESS_DB_HOST:      database
            WORDPRESS_DB_USER:      $PROJECT_NAME
            WORDPRESS_DB_PASSWORD:  $PROJECT_NAME
            WORDPRESS_DB_NAME:      $PROJECT_NAME
        profiles: [ tools ]

volumes:
    db_data:
${PORT_BASE:+
configs:
    listen:
        content: Listen $SITE_PORT
}
EOF
    fi

}

composehack() {

    if ! grep -q "user\:" "docker-compose.yml"; then
        echo "Adding user configuration line to docker-compose.yml for GNU/Linux users."
        sed -i "/image\:\ [c,n,p,w]/{s@^\( \+\)@\1user\: $PROJECT_UID\:$PROJECT_GID${PROJECT_GROUPS:+\n\1group_add\:$PROJECT_GROUPS}\n\1@}" docker-compose.yml
    fi

}

composerjson() {

    if [[ ! -f composer.json ]]; then
        cat << EOF > composer.json
{
    "name": "$PROJECT_NAME/$PROJECT_NAME",
    "type": "project",
    "config": {
        "allow-plugins": {
            "dealerdirect/phpcodesniffer-composer-installer": true
        },
        "platform": {
            "php": "$PHP_VERSION"
        }
    }
}
EOF
    fi

}

configphpunit() {

    if [[ ! -f phpunit.xml ]]; then
        cat << 'EOF' > phpunit.xml
<?xml version="1.0" encoding="UTF-8"?>
<phpunit xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:noNamespaceSchemaLocation="vendor/phpunit/phpunit/phpunit.xsd"
         bootstrap="vendor/autoload.php"
         cacheDirectory=".phpunit.cache"
         colors="true">
    <testsuites>
        <testsuite name="default">
            <directory>tests/php</directory>
        </testsuite>
    </testsuites>
    <source>
        <include>
            <directory>src</directory>
        </include>
    </source>
</phpunit>
EOF
    fi

}

configphpunitwatcher() {

    if [[ ! -f phpunit-watcher.yml ]]; then
        cat << EOF > phpunit-watcher.yml
watch:
    directories:
        - src
        - tests
    fileMask: '*.php'
    notifications:
        passingTests: false
    phpunit:
        binaryPath: vendor/bin/phpunit
        arguments: '--stop-on-failure'
        timeout: 180
EOF
    fi

}

gitignore() {

    if [[ ! -f .gitignore ]]; then
        cat << EOF > .gitignore
## Docker related

/docker-compose.yml

## Node/JavaScript related

/.cache
/.config
/.eslintrc.mjs
/.npm
/.pnp.cjs
/.yarn
/.yarnrc
/.yarnrc.yml
/jest.config.js
/node_modules
/package.json
/tsconfig.json
/yarn.lock

## PHP related

/.phpdoc
/.phpunit.cache
/composer.json
/composer.lock
/phpcs.xml
/phpunit-watcher.yml
/phpunit.xml
/vendor

## WordPress related

.htaccess
index.php
license.txt
readme.html
wp-activate.php
wp-admin/
wp-blog-header.php
wp-comments-post.php
wp-config-docker.php
wp-config-sample.php
wp-config.php
wp-content/
wp-cron.php
wp-includes/
wp-links-opml.php
wp-load.php
wp-login.php
wp-mail.php
wp-settings.php
wp-signup.php
wp-trackback.php
xmlrpc.php
EOF
    fi

}

yarninit() {

    ## yarn init also creates these files, remove the ones that did not exist before
    local extras=(.editorconfig .gitattributes .git README.md) created=() file

    for file in "${extras[@]}"; do
        [[ -e $file ]] || created+=("$file")
    done

    docker compose run --rm node corepack yarn@$YARN_VERSION init

    for file in "${created[@]}"; do
        rm -rf "./$file"
    done

}

start() {

    compose

    if [[ "$OSTYPE" == "linux-gnu"* ]]; then

        composehack

    fi

    configphpunitwatcher
    gitignore

    if [[ ! -d src ]]; then

        ## Creating directory structure
        mkdir -p {src/{assets/{ts,scss,fonts,img},parts,patterns,styles,templates},tests/{ts,php}}

        ## Setting up node related stuff
        yarninit

        ## Setting up php related stuff
        composerjson
        configphpunit

        docker compose run --rm composer require --dev \
            dealerdirect/phpcodesniffer-composer-installer:1.2.1 \
            squizlabs/php_codesniffer:3.13.6 \
            wp-coding-standards/wpcs:3.4.1 \
            sirbrillig/phpcs-variable-analysis:3.0.0 \
            phpcompatibility/phpcompatibility-wp:2.1.8 \
            phpunit/phpunit:13.5.2 \
            spatie/phpunit-watcher:1.25.0
        cp vendor/wp-coding-standards/wpcs/phpcs.xml.dist.sample phpcs.xml

    else

        docker compose run --rm composer install
        docker compose run --rm node yarn install

    fi

    ## waits until the database is ready and WordPress is copied
    docker compose up -d && \
    docker compose run --rm wpcli && \
    echo "Site: $SITE_URL  phpMyAdmin: http://localhost:$MYADMIN_PORT"
    ## `ls /usr/bin | grep terminal` -- sh -c "docker compose run --rm phpunit-watcher watch"

}

if ! declare -F "${1:-}" > /dev/null; then
    echo "Usage: $0 {start|clean|autoload}" >&2
    exit 1
fi

"$1" "${@:2}"
