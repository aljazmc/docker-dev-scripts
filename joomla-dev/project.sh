#!/bin/bash

set -euo pipefail

## Variables

PROJECT_NAME=$(basename "$PWD") ## PROJECT_NAME = parent directory
PROJECT_UID=$(id -u)
PROJECT_GID=$(id -g)
PROJECT_GROUPS=$({ id -G; stat -c %g /dev/dri/* /dev/kvm /dev/snd/* || true; } 2>/dev/null | tr ' ' '\n' | sort -un \
    | sed "/^0\?$/d; /^$PROJECT_GID$/d" | sed 's/.*/\\n\\1    - "&"/' | tr -d '\n') ## your groups and those of the GPU, KVM and sound devices, as group_add lines for composehack
PHP_VERSION=8.5.13
ADMIN_PASSWORD="$PROJECT_NAME-password" ## Joomla requires at least 12 characters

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

    ## Joomla makes configuration.php read-only
    [[ -f configuration.php ]] && chmod u+w configuration.php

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
        working_dir: /app
        command: [ composer, install ]
        volumes:
            - .:/app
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

    joomla:
        image: joomla:6.2.2-php${PHP_VERSION%.*}-apache
        working_dir: /var/www/html
        volumes:
            - .:/var/www/html
        ports:
            - 127.0.0.1:$SITE_PORT:80
        environment:
            JOOMLA_DB_HOST:         database
            JOOMLA_DB_USER:         $PROJECT_NAME
            JOOMLA_DB_PASSWORD:     $PROJECT_NAME
            JOOMLA_DB_NAME:         $PROJECT_NAME
            JOOMLA_SITE_NAME:       $PROJECT_NAME
            JOOMLA_ADMIN_USER:      $PROJECT_NAME
            JOOMLA_ADMIN_USERNAME:  $PROJECT_NAME
            JOOMLA_ADMIN_PASSWORD:  $ADMIN_PASSWORD
            JOOMLA_ADMIN_EMAIL:     foo@bar.com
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
        image: php:$PHP_VERSION-cli-alpine3.25
        working_dir: "$PWD"
        volumes:
            - .:$PWD
        entrypoint: vendor/bin/phpunit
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

gitignore() {

    if [[ ! -f .gitignore ]]; then
        cat << EOF > .gitignore
## Docker related

/docker-compose.yml

## PHP related

/.phpunit.cache
/composer.lock
/vendor

## Joomla related

/.htaccess
/.joomla-initializing
/LICENSE.txt
/README.txt
/administrator
/api
/cache
/cli
/components
/configuration.php
/files
/htaccess.txt
/images
/includes
/index.php
/installation
/language
/layouts
/libraries
/media
/modules
/plugins
/robots.txt.dist
/templates
/tmp
/web.config.txt
EOF
    fi

}

start() {

    compose

    if [[ "$OSTYPE" == "linux-gnu"* ]]; then

        composehack

    fi

    gitignore

    if [[ ! -f composer.json ]]; then

        mkdir -p src tests

        cat << EOF > composer.json
{
    "name": "$PROJECT_NAME/$PROJECT_NAME",
    "type": "project",
    "config": {
        "platform": {
            "php": "$PHP_VERSION"
        }
    }
}
EOF

        cat << 'EOF' > phpcs.xml
<?xml version="1.0"?>
<ruleset name="project">
    <file>src</file>
    <file>tests</file>
    <rule ref="PSR12"/>
</ruleset>
EOF

        cat << 'EOF' > phpunit.xml
<?xml version="1.0" encoding="UTF-8"?>
<phpunit xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:noNamespaceSchemaLocation="vendor/phpunit/phpunit/phpunit.xsd"
         bootstrap="vendor/autoload.php"
         cacheDirectory=".phpunit.cache"
         colors="true">
    <testsuites>
        <testsuite name="default">
            <directory>tests</directory>
        </testsuite>
    </testsuites>
    <source>
        <include>
            <directory>src</directory>
        </include>
    </source>
</phpunit>
EOF

        docker compose run --rm composer require --dev \
            phpunit/phpunit:13.5.2 \
            squizlabs/php_codesniffer:4.0.4

    else

        docker compose run --rm composer install

    fi

    docker compose up -d

    echo "Waiting for the Joomla installation to finish."
    for _ in {1..90}; do
        [[ -f configuration.php && ! -d installation ]] && break
        sleep 2
    done

    if [[ ! -f configuration.php || -d installation ]]; then
        echo "Joomla is not installed after 3 minutes, see docker compose logs joomla." >&2
        return 1
    fi

    echo "Site: $SITE_URL  Administrator: $SITE_URL/administrator ($PROJECT_NAME / $ADMIN_PASSWORD)  phpMyAdmin: http://localhost:$MYADMIN_PORT"

}

if ! declare -F "${1:-}" > /dev/null; then
    echo "Usage: $0 {start|clean|autoload}" >&2
    exit 1
fi

"$1" "${@:2}"
