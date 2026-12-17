#!/bin/bash

set -euo pipefail

## Variables

PROJECT_NAME=$(basename "$PWD") ## PROJECT_NAME = parent directory
PROJECT_UID=$(id -u)
PROJECT_GID=$(id -g)
PROJECT_GROUPS=$({ id -G; stat -c %g /dev/dri/* /dev/kvm /dev/snd/* || true; } 2>/dev/null | tr ' ' '\n' | sort -un \
    | sed "/^0\?$/d; /^$PROJECT_GID$/d" | sed 's/.*/\\n\\1    - "&"/' | tr -d '\n') ## your groups and those of the GPU, KVM and sound devices, as group_add lines for composehack
USER=django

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
        SITE_PORT=8000
        ADMINER_PORT=8080
    elif [[ $PORT_BASE =~ ^[1-9][0-9]{3,4}$ ]] && ((PORT_BASE >= 1024 && PORT_BASE <= 65534)); then
        SITE_PORT=$PORT_BASE
        ADMINER_PORT=$((PORT_BASE + 1))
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
    adminer:
        image: adminer:6.3.2
        environment:
            ADMINER_DEFAULT_SERVER:     database
        ports:
            - 127.0.0.1:$ADMINER_PORT:8080
        depends_on:
            - database

    database:
        image: postgres:19.0
        volumes:
            - db_data:/var/lib/postgresql
        environment:
            POSTGRES_DB:                $PROJECT_NAME
            POSTGRES_USER:              $PROJECT_NAME
            POSTGRES_PASSWORD:          $PROJECT_NAME
        healthcheck:
            test: [ CMD, pg_isready, -U, $PROJECT_NAME, -d, $PROJECT_NAME ]
            interval: 5s
            timeout: 5s
            retries: 30

    django:
        build: .
        working_dir: /home/$USER
        volumes:
            - .:/home/$USER
        command: [ python, manage.py, runserver, 0.0.0.0:8000 ]
        ports:
            - 127.0.0.1:$SITE_PORT:8000
        environment:
            HOME:                       /home/$USER
            DATABASE_HOST:              database
            DATABASE_NAME:              $PROJECT_NAME
            DATABASE_USER:              $PROJECT_NAME
            DATABASE_PASSWORD:          $PROJECT_NAME
        depends_on:
            database:
                condition: service_healthy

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

## Python related

/.cache
/.venv
__pycache__/
*.py[cod]

## Django related

/db.sqlite3
/media
/staticfiles
EOF
    fi

}

django() {

    if [[ ! -f requirements.txt ]]; then
        cat << EOF > requirements.txt
Django==6.1.4
psycopg[binary]==3.3.10
EOF
    fi

    docker compose run --rm --no-deps django sh -c " \
        [ -d .venv ] || python3 -m venv .venv \
        && pip install pip==26.3.1 \
        && pip install -r requirements.txt"

    if [[ ! -f manage.py ]]; then

        docker compose run --rm --no-deps django django-admin startproject config .

        cat << 'EOF' >> config/settings.py


# Settings for the services in docker-compose.yml

import os  # noqa: E402

ALLOWED_HOSTS = ['localhost', '127.0.0.1', '[::1]']

DATABASES = {
    'default': {
        'ENGINE': 'django.db.backends.postgresql',
        'HOST': os.environ['DATABASE_HOST'],
        'NAME': os.environ['DATABASE_NAME'],
        'USER': os.environ['DATABASE_USER'],
        'PASSWORD': os.environ['DATABASE_PASSWORD'],
    }
}
EOF

    fi

    docker compose run --rm django python manage.py migrate
    docker compose run --rm django python manage.py shell -c "
from django.contrib.auth import get_user_model
User = get_user_model()
if not User.objects.filter(username='$PROJECT_NAME').exists():
    User.objects.create_superuser('$PROJECT_NAME', 'foo@bar.com', '$PROJECT_NAME')
    print('Created superuser $PROJECT_NAME')
"
    docker compose run --rm django python manage.py test

}

start() {

    compose

    if [[ "$OSTYPE" == "linux-gnu"* ]]; then

        composehack

    fi

    gitignore
    django

    docker compose up -d && \
    echo "Site: $SITE_URL  Admin: $SITE_URL/admin  Adminer: http://localhost:$ADMINER_PORT"

}

if ! declare -F "${1:-}" > /dev/null; then
    echo "Usage: $0 {start|clean}" >&2
    exit 1
fi

"$1" "${@:2}"
