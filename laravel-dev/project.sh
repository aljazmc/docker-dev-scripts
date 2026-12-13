#!/bin/bash

set -euo pipefail

## Variables

PROJECT_NAME=$(basename "$PWD") ## PROJECT_NAME = parent directory
PROJECT_UID=$(id -u)
PROJECT_GID=$(id -g)
PROJECT_GROUPS=$({ id -G; stat -c %g /dev/dri/* /dev/kvm /dev/snd/* || true; } 2>/dev/null | tr ' ' '\n' | sort -un \
    | sed "/^0\?$/d; /^$PROJECT_GID$/d" | sed 's/.*/\\n\\1    - "&"/' | tr -d '\n') ## your groups and those of the GPU, KVM and sound devices, as group_add lines for composehack
PHP_VERSION=8.6.0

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

    laravel:
        build:
            context: .
            args:
                PHP_VERSION: $PHP_VERSION
        working_dir: /var/www/html
        volumes:
            - .:/var/www/html
        ports:
            - 127.0.0.1:$SITE_PORT:80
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

    node:
        image: aljazmc/node-alpine:26.13.1
        working_dir: "$PWD"
        volumes:
            - .:$PWD
        environment:
            HOME:       "$PWD"
            NODE_ENV:   development
            PATH:       "$PWD/node_modules/.bin:\$PATH"
        network_mode: host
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

dotenv() {

    if [[ ! -f .env ]]; then
        cp .env.example .env
        sed -i -e '/^#\? *DB_/d' -e "s|^APP_URL=.*|APP_URL=$SITE_URL|" .env
        cat << EOF >> .env

DB_CONNECTION=mariadb
DB_HOST=database
DB_PORT=3306
DB_DATABASE=$PROJECT_NAME
DB_USERNAME=$PROJECT_NAME
DB_PASSWORD=$PROJECT_NAME
EOF
        docker compose run --rm laravel php artisan key:generate
    fi

}

gitignore() {

    touch .gitignore

    for entry in /docker-compose.yml /.cache /.config /.npm; do
        if ! grep -qxF "$entry" .gitignore; then
            echo "$entry" >> .gitignore
        fi
    done

}

start() {

    compose

    if [[ "$OSTYPE" == "linux-gnu"* ]]; then

        composehack

    fi

    if [[ ! -f artisan ]]; then

        ## composer create-project needs an empty directory
        rm -rf laravel
        docker compose run --rm composer create-project \
            --no-install --no-scripts --no-interaction laravel/laravel laravel 13.11.0
        rm -f laravel/README.md
        cp -a laravel/. .
        rm -rf laravel

        ## resolve dependencies for the PHP version of the laravel service
        docker compose run --rm composer config platform.php "$PHP_VERSION"

        ## the project asks for ranges of these
        docker compose run --rm composer require --no-update \
            laravel/framework:13.46.0 \
            laravel/tinker:3.2.0
        docker compose run --rm composer require --no-update --dev \
            fakerphp/faker:1.24.1 \
            laravel/pail:1.3.0 \
            laravel/pao:1.1.6 \
            laravel/pint:1.32.3 \
            mockery/mockery:1.6.15 \
            nunomaduro/collision:8.9.6 \
            phpunit/phpunit:12.5.45
        docker compose run --rm node npm pkg set \
            devDependencies.@tailwindcss/vite=4.3.5 \
            devDependencies.concurrently=10.1.0 \
            devDependencies.laravel-vite-plugin=3.2.1 \
            devDependencies.tailwindcss=4.3.5 \
            devDependencies.vite=8.4.2 \
            optionalDependencies.@laravel/multiplex=0.4.5

    fi

    gitignore

    docker compose run --rm composer install
    dotenv
    docker compose run --rm laravel php artisan migrate --force

    docker compose run --rm node npm install
    docker compose run --rm node npm run build

    docker compose up -d && \
    echo "Site: $SITE_URL  phpMyAdmin: http://localhost:$MYADMIN_PORT"

}

if ! declare -F "${1:-}" > /dev/null; then
    echo "Usage: $0 {start|clean}" >&2
    exit 1
fi

"$1" "${@:2}"
