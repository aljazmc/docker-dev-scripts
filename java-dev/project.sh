#!/bin/bash

set -euo pipefail

## Variables

#PROJECT_NAME=`echo ${PWD##*/}` ## PROJECT_NAME = parent directory
PROJECT_UID=$(id -u)
PROJECT_GID=$(id -g)
PROJECT_GROUPS=$({ id -G; stat -c %g /dev/dri/* /dev/kvm /dev/snd/* || true; } 2>/dev/null | tr ' ' '\n' | sort -un \
    | sed "/^0\?$/d; /^$PROJECT_GID$/d" | sed 's/.*/\\n\\1    - "&"/' | tr -d '\n') ## your groups and those of the GPU, KVM and sound devices, as group_add lines for composehack
USER=java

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

compose() {

    if [[ ! -f docker-compose.yml ]]; then
        cat << EOF > docker-compose.yml
services:
    java:
        build: .
        working_dir: /home/$USER
        volumes:
            - .:/home/$USER
EOF
    fi

}

composehack() {

    if ! grep -q "user\:" "docker-compose.yml"; then
        echo "Adding user configuration line to docker-compose.yml for GNU/Linux users."
        sed -i "/working_dir\:/{s@^\( \+\)@\1user\: $PROJECT_UID\:$PROJECT_GID${PROJECT_GROUPS:+\n\1group_add\:$PROJECT_GROUPS}\n\1@}" docker-compose.yml
    fi

}

java() {

    if [[ ! -f HelloWorld.java ]]; then
        cat << EOF > HelloWorld.java
public class HelloWorld {
    public static void main(String[] args) {
        // Prints "Hello, World" in the terminal window.
        System.out.println("Hello, World");
    }
}
EOF
    fi

    docker compose run --rm java sh -c " \
        javac HelloWorld.java \
        && java HelloWorld \
        && printenv"

}

start() {

    compose

    if [[ "$OSTYPE" == "linux-gnu"* ]]; then

        composehack

    fi

    java

}

if ! declare -F "${1:-}" > /dev/null; then
    echo "Usage: $0 {start|clean}" >&2
    exit 1
fi

"$1" "${@:2}"
