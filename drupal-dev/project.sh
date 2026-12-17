#!/bin/bash

set -euo pipefail

## Variables

PROJECT_NAME=$(basename "$PWD") ## PROJECT_NAME = parent directory
PROJECT_UID=$(id -u)
PROJECT_GID=$(id -g)
PROJECT_GROUPS=$({ id -G; stat -c %g /dev/dri/* /dev/kvm /dev/snd/* || true; } 2>/dev/null | tr ' ' '\n' | sort -un \
    | sed "/^0\?$/d; /^$PROJECT_GID$/d" | sed 's/.*/\\n\\1    - "&"/' | tr -d '\n') ## your groups and those of the GPU, KVM and sound devices, as group_add lines for composehack

## Functions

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
        docker compose down -v --rmi all --remove-orphans
    fi

    ## Drupal makes web/sites/default read-only
    [[ -d web/sites ]] && chmod -R u+w web/sites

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

    drupal:
        build: .
        working_dir: /opt/drupal
        volumes:
            - .:/opt/drupal
        ports:
            - 127.0.0.1:$SITE_PORT:80
        environment:
            COMPOSER_HOME:          /tmp/composer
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

/vendor

## Drupal related

/web/core
/web/libraries
/web/modules/contrib
/web/profiles/contrib
/web/themes/contrib
/web/sites/*/files
/web/sites/*/private
/web/sites/*/services.yml
/web/sites/*/settings.php
/web/sites/*/settings.local.php
/web/sites/simpletest
EOF
    fi

}

phpcs() {

    if [[ ! -f phpcs.xml ]]; then
        cat << EOF > phpcs.xml
<?xml version="1.0"?>
<ruleset name="$PROJECT_NAME">
    <arg name="extensions" value="php,module,inc,install,test,profile,theme,info,yml"/>
    <file>web/modules/custom</file>
    <file>web/themes/custom</file>
    <exclude-pattern>*/node_modules/*</exclude-pattern>
    <rule ref="Drupal"/>
    <rule ref="DrupalPractice"/>
</ruleset>
EOF
    fi

}

installer() {

    ## the command `dr install` of Drupal 12 can only do SQLite, and Drush 15 has none
    if [[ ! -f install.php ]]; then
        cat << EOF > install.php
<?php

/**
 * @file
 * Installs the standard profile into the empty database: php install.php.
 */

chdir(__DIR__ . '/web');
\$autoloader = require 'autoload.php';
require_once 'core/includes/install.core.inc';

install_drupal(\$autoloader, [
  'interactive' => FALSE,
  'parameters' => ['profile' => 'standard', 'langcode' => 'en'],
  'forms' => [
    'install_settings_form' => [
      'driver' => 'Drupal\\mysql\\Driver\\Database\\mysql',
      'Drupal\\mysql\\Driver\\Database\\mysql' => [
        'host' => 'database',
        'port' => '3306',
        'database' => '$PROJECT_NAME',
        'username' => '$PROJECT_NAME',
        'password' => '$PROJECT_NAME',
      ],
    ],
    'install_configure_form' => [
      'site_name' => '$PROJECT_NAME',
      'site_mail' => 'foo@bar.com',
      'account' => [
        'name' => '$PROJECT_NAME',
        'mail' => 'foo@bar.com',
        'pass' => ['pass1' => '$PROJECT_NAME', 'pass2' => '$PROJECT_NAME'],
      ],
      'enable_update_status_module' => TRUE,
      'enable_update_status_emails' => NULL,
    ],
  ],
]);

echo 'Installed Drupal ' . \Drupal::VERSION . ".\n";
EOF
    fi

}

start() {

    compose

    if [[ "$OSTYPE" == "linux-gnu"* ]]; then

        composehack

    fi

    gitignore
    phpcs

    if [[ ! -f composer.json ]]; then

        ## composer create-project needs an empty directory
        rm -rf drupal
        docker compose run --rm --no-deps drupal composer create-project \
            --no-install --no-interaction drupal/recommended-project drupal 12.0.1
        cp -a drupal/. .
        rm -rf drupal

        mkdir -p web/{modules,themes}/custom

        ## the project asks for any ^12 of these
        docker compose run --rm --no-deps drupal composer require --no-update \
            drupal/core-composer-scaffold:12.0.1 \
            drupal/core-project-message:12.0.1 \
            drupal/core-recipe-unpack:12.0.1 \
            drupal/core-recommended:12.0.1
        ## the first Drush for Drupal 12; its code generator has no release for it yet
        docker compose run --rm --no-deps drupal composer require \
            drush/drush:15.0.0-rc1 chi-teck/drupal-code-generator:4.x-dev#ee02eb9
        docker compose run --rm --no-deps drupal composer config \
            allow-plugins.dealerdirect/phpcodesniffer-composer-installer true
        docker compose run --rm --no-deps drupal composer require --dev drupal/coder:9.0.1
        ## the project locks 8.8.0, which has a security hole (GHSA-jxpx-53gf-mvvw)
        docker compose run --rm --no-deps drupal composer update guzzlehttp/guzzle:8.8.1

    else

        docker compose run --rm --no-deps drupal composer install

    fi

    installer

    ## the commands for settings are there once Drupal is installed
    if ! docker compose run --rm drupal dr config:get system.site uuid > /dev/null 2>&1; then
        docker compose run --rm drupal php install.php
    fi

    docker compose up -d && \
    echo "Site: $SITE_URL  phpMyAdmin: http://localhost:$MYADMIN_PORT"

}

if ! declare -F "${1:-}" > /dev/null; then
    echo "Usage: $0 {start|clean}" >&2
    exit 1
fi

"$1" "${@:2}"
