#!/bin/bash

set -euo pipefail

## Check if OS is GNU/Linux

if [[ "$OSTYPE" != "linux-gnu"* ]]; then
    echo "Script runs only on GNU/Linux OS. Exiting..." >&2
    exit 1
fi

## Check if Docker compose plugin is installed

if ! docker compose version > /dev/null 2>&1; then
    echo "Compose plugin is not installed. Exiting..." >&2
    exit 1
fi

## Variables

#PROJECT_NAME=`echo ${PWD##*/}` ## PROJECT_NAME = parent directory
PROJECT_UID=$(id -u)
PROJECT_GID=$(id -g)
PROJECT_GROUPS=$({ id -G; stat -c %g /dev/dri/* /dev/kvm /dev/snd/* || true; } 2>/dev/null | tr ' ' '\n' | sort -un \
    | sed "/^0\?$/d; /^$PROJECT_GID$/d" | sed 's/.*/\\n\\1    - "&"/' | tr -d '\n') ## your groups and those of the GPU, KVM and sound devices, as group_add lines for composehack
AMD_GPU=$(grep -l 0x1002 /sys/class/drm/renderD*/device/vendor 2>/dev/null | head -n 1 || true)
AMD_PRIME=${AMD_GPU:+pci-$(basename "$(readlink -f "${AMD_GPU%/vendor}")" | tr :. __)}
DRI_DEVICE=$(ls -d /dev/dri 2>/dev/null || true)
SND_DEVICE=$(ls -d /dev/snd 2>/dev/null || true)
DEVICES=$DRI_DEVICE$SND_DEVICE ## none in a CI container, where "devices:" would be left empty
MACHINE_ID=$(find /etc/machine-id /var/lib/dbus/machine-id -maxdepth 0 2>/dev/null | head -n 1 || true)
XAUTH=$(ls "${XAUTHORITY:-$HOME/.Xauthority}" 2>/dev/null || true) ## mounted only if it exists, as Docker would create a directory in its place
# shellcheck disable=SC2016 ## left to docker compose, which reads XAUTHORITY and HOME whenever it starts the container
XAUTH_PATH='${XAUTHORITY:-$HOME/.Xauthority}'
NVIDIA_GPU=$(ls /dev/nvidiactl 2>/dev/null || true)
NVIDIA_TOOLKIT=$(command -v nvidia-container-runtime-hook || true)
NVIDIA=${NVIDIA_GPU:+${NVIDIA_TOOLKIT:+yes}}
USER=ocaml

## every opam package as of this commit of opam-repository
OPAM_REPOSITORY=8539128dde7dc72720a0031cf7cc5ff5c5eb0bae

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
        if [[ -n $NVIDIA_GPU && -z $NVIDIA_TOOLKIT ]]; then
            echo "NVIDIA GPU found, but NVIDIA Container Toolkit is not installed. The container will not use the NVIDIA GPU." >&2
        fi
        cat << EOF > docker-compose.yml
services:
    ocaml:
        build: .
        working_dir: /home/$USER
        volumes:
            - .:/home/$USER
            - /tmp/.X11-unix:/tmp/.X11-unix
            - /run/user/$PROJECT_UID:/run/user/$PROJECT_UID
${MACHINE_ID:+            - $MACHINE_ID:/etc/machine-id:ro
            - $MACHINE_ID:/var/lib/dbus/machine-id:ro
}${XAUTH:+            - $XAUTH_PATH:$XAUTH_PATH:ro
}        environment:
            DISPLAY: \${DISPLAY:-:0}
            XDG_RUNTIME_DIR: /run/user/$PROJECT_UID
${XAUTH:+            XAUTHORITY: $XAUTH_PATH
}${AMD_PRIME:+            DRI_PRIME: $AMD_PRIME
}${NVIDIA:+            NVIDIA_DRIVER_CAPABILITIES: all
            __NV_PRIME_RENDER_OFFLOAD: 1
            __GLX_VENDOR_LIBRARY_NAME: nvidia
            __VK_LAYER_NV_optimus: NVIDIA_only
}${DEVICES:+        devices:
}${DRI_DEVICE:+            - /dev/dri:/dev/dri
}${SND_DEVICE:+            - /dev/snd:/dev/snd
}${NVIDIA:+        deploy:
            resources:
                reservations:
                    devices:
                        - driver: nvidia
                          count: all
                          capabilities: [gpu]
}        network_mode: host
EOF
    fi

}

composehack() {

    if ! grep -q "user\:" "docker-compose.yml"; then
        echo "Adding user configuration line to docker-compose.yml for GNU/Linux users."
        sed -i "/working_dir\:/{s@^\( \+\)@\1user\: $PROJECT_UID\:$PROJECT_GID${PROJECT_GROUPS:+\n\1group_add\:$PROJECT_GROUPS}\n\1@}" docker-compose.yml
    fi

}

opam() {

    if [[ ! -d .opam ]]; then
        docker compose run --rm ocaml sh -c " \
            opam init --yes --no-setup --disable-sandboxing default git+https://github.com/ocaml/opam-repository#$OPAM_REPOSITORY \
            && opam config list \
            && opam install --yes core \
            && echo \"test -r '/home/$USER/.opam/opam-init/init.sh' && . '/home/$USER/.opam/opam-init/init.sh' > /dev/null 2> /dev/null || true\" >> ~/.profile"
    fi

}

ocaml() {

    if [[ ! -d helloworld ]]; then
        docker compose run --rm ocaml sh -c "dune init proj helloworld"
    fi

    docker compose run --rm ocaml sh -c " \
        cd helloworld \
        && dune build \
        && dune exec helloworld \
        && printenv"

}

start() {

    compose
    composehack
    opam
    ocaml

}

if ! declare -F "${1:-}" > /dev/null; then
    echo "Usage: $0 {start|clean}" >&2
    exit 1
fi

"$1" "${@:2}"
