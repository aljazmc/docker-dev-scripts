# docker-dev-scripts

[![CI](https://github.com/aljazmc/docker-dev-scripts/actions/workflows/ci.yml/badge.svg)](https://github.com/aljazmc/docker-dev-scripts/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Docker](https://img.shields.io/badge/Docker-Compose-2496ed?logo=docker&logoColor=white)](https://docs.docker.com/compose/)
[![Debian 13.8](https://img.shields.io/badge/Debian-13.8-a81d33?logo=debian&logoColor=white)](https://www.debian.org/)
[![Bash](https://img.shields.io/badge/Bash-project.sh-4eaa25?logo=gnubash&logoColor=white)](https://www.gnu.org/software/bash/)
[![Environments](https://img.shields.io/badge/environments-19%20%2B%205%20labs-0a7bbb)](#environments)
[![ShellCheck](https://img.shields.io/badge/ShellCheck-checked-4eaa25?logo=gnubash&logoColor=white)](https://www.shellcheck.net/)
[![Conventional Commits](https://img.shields.io/badge/Conventional%20Commits-1.0.0-fe5196?logo=conventionalcommits&logoColor=white)](https://www.conventionalcommits.org/)

Development environments in Docker that start with one command: 19 for
languages, mobile apps, games and the web, and 5 monitoring labs. Nothing but
Docker needs to be installed on the host.

Each environment has its own directory. `./project.sh start` sets it up and
runs it, `./project.sh clean` removes it.

**Contents:** [Features](#features) · [Quick start](#quick-start) ·
[Requirements](#requirements) · [Environments](#environments) ·
[Ports](#ports) · [Structure](#structure) ·
[Troubleshooting](#troubleshooting) ·
[Continuous integration](#continuous-integration) ·
[Contributing](#contributing) · [License](#license)

## Features

- **Fully automated setup.** `./project.sh start` builds or pulls the
  images, generates `docker-compose.yml` and a working example project,
  installs the dependencies and runs it.
- **Nothing overwritten.** Existing project files are kept, so you can
  develop your own project in place of the example and run
  `./project.sh start` again.
- **Files owned by you.** On GNU/Linux the containers that write to your
  directory run with your user and group id, so you can edit and delete what
  they create.
- **Simple cleanup.** `./project.sh clean` lists the files it is about to
  remove and asks first.
- **GPU, display and sound.** The graphical environments use the host's GPU
  (Intel, AMD, NVIDIA), X server and PipeWire/PulseAudio.
- **Monitoring labs.** Checkmk, Icinga, Prometheus, VictoriaMetrics and
  Zabbix watch a WordPress site, with Grafana.

## Quick start

```sh
git clone https://github.com/aljazmc/docker-dev-scripts.git
cd docker-dev-scripts/node-dev   # or any other environment
./project.sh start               # set it up and run it
./project.sh clean               # remove it, your own files in it too
```

Each environment's `README.md` lists its URLs, credentials and further
commands.

## Requirements

- **GNU/Linux with bash.** The environments are developed and tested on it.
  `android-dev`, `bevy-dev`, `godot-dev`, `heaps-dev`, `ocaml-dev` and
  `reactnative-dev` require it; the others need only bash and Docker.
- **[Docker](https://docs.docker.com/engine/install/)** with the Compose
  plugin, installed and running.
- **`/dev/kvm` and `mate-terminal`**, only for `android-dev` and
  `reactnative-dev`: their emulator needs hardware virtualization.

## Environments

### Languages

| Environment | Stack | `./project.sh start` |
| --- | --- | --- |
| [gcc-dev](gcc-dev/) | C with GCC | compiles and runs `main.c` |
| [go-dev](go-dev/) | Go | builds and runs `main.go` |
| [haskell-dev](haskell-dev/) | Haskell with Stack | compiles and runs `helloworld.hs` |
| [java-dev](java-dev/) | Java (OpenJDK) | compiles and runs `HelloWorld.java` |
| [node-dev](node-dev/) | Node.js with Yarn | creates `package.json` or installs its dependencies |
| [ocaml-dev](ocaml-dev/) | OCaml with opam and Dune | sets up opam, builds and runs a Dune project |
| [python-dev](python-dev/) | Python | compiles and runs `hello.py` |
| [rust-dev](rust-dev/) | Rust | installs the stable toolchain, compiles and runs `hello.rs` |

### Mobile

| Environment | Stack | `./project.sh start` |
| --- | --- | --- |
| [android-dev](android-dev/) | Android, Kotlin and Jetpack Compose | downloads the SDK, builds the app and runs it in the emulator |
| [reactnative-dev](reactnative-dev/) | React Native for Android | downloads the SDK, creates the app and runs it in the emulator |

### Games

| Environment | Stack | `./project.sh start` |
| --- | --- | --- |
| [bevy-dev](bevy-dev/) | Bevy (Rust) | builds and runs a game; bundles for Linux and Windows |
| [godot-dev](godot-dev/) | Godot 4.7 with C# | builds and runs a game; bundles for Linux, Windows and macOS |
| [heaps-dev](heaps-dev/) | Heaps on HashLink (Haxe) | builds and runs a game; bundles for Linux, Windows and macOS |

### Web

| Environment | Stack | `./project.sh start` |
| --- | --- | --- |
| [django-dev](django-dev/) | Django, PostgreSQL, Adminer | generates a project, migrates, starts the server |
| [drupal-dev](drupal-dev/) | Drupal 11, MariaDB, phpMyAdmin | generates a Composer project, installs Drupal with Drush |
| [joomla-dev](joomla-dev/) | Joomla, MariaDB, phpMyAdmin | installs Joomla, adds PHPUnit and PHP_CodeSniffer |
| [lamp-dev](lamp-dev/) | Apache, MariaDB, PHP 8.4, phpMyAdmin | generates a tested PHP project, starts the services |
| [laravel-dev](laravel-dev/) | Laravel, MariaDB, phpMyAdmin, Node.js | generates a project, migrates, builds the assets |
| [wordpress-dev](wordpress-dev/) | WordPress, MariaDB, PHP 8.4, Node.js, phpMyAdmin | sets up theme development, installs WordPress |

### Monitoring labs

| Environment | Stack | `./project.sh start` |
| --- | --- | --- |
| [checkmk-lab](checkmk-lab/) | WordPress, Checkmk, Grafana | monitors WordPress, Apache and MariaDB |
| [icinga-lab](icinga-lab/) | WordPress, Icinga, InfluxDB, Grafana | monitors WordPress, Apache and MariaDB |
| [prometheus-lab](prometheus-lab/) | WordPress, Prometheus, exporters, Grafana | monitors WordPress, Apache and MariaDB |
| [victoriametrics-lab](victoriametrics-lab/) | WordPress, VictoriaMetrics, exporters, Grafana | monitors WordPress, Apache and MariaDB |
| [zabbix-lab](zabbix-lab/) | WordPress, Zabbix, Grafana | monitors WordPress, Apache and MariaDB |

## Ports

The web environments and labs publish their services on `localhost`:

| Service | Port |
| --- | --- |
| Site | 80 (`django-dev`: 8000) |
| phpMyAdmin or Adminer | 8080 |
| Grafana | 3000 |
| Monitoring | 8081 (Checkmk, Icinga, Zabbix), 8428 (VictoriaMetrics), 9090 (Prometheus) |

As they share these ports, only one of them runs at a time. To run another one
next to it, give it ports of its own, in a row from `PORT_BASE` on:

```sh
PORT_BASE=9000 ./project.sh start   # 9000, 9001 and so on
```

## Structure

Each environment directory contains:

- `project.sh`: generates `docker-compose.yml` and the project files, then
  starts the environment. Its argument is the function to run: `start` and
  `clean` everywhere, and others such as `bundleforlinux`, `autoload` or
  `traffic` where the environment's `README.md` mentions them.
- `Dockerfile`: builds the development image, mostly from `debian:13.8`.
  `joomla-dev`, `wordpress-dev` and the labs have none, as they use prebuilt
  images only.
- `README.md`: describes what `start` does, the generated files, the services
  and the license of the main project.

Everything else in an environment directory is generated and ignored by git.

> [!CAUTION]
> `./project.sh clean` removes **your own files too**. It is meant for
> developing `project.sh` itself, so change it before you develop a project of
> your own in an environment. It removes:
>
> - all files in the environment directory except `Dockerfile`, `project.sh`
>   and `README.md`
> - the environment's containers, networks, volumes (with the databases) and
>   images, with `docker compose down -v --rmi all --remove-orphans`
>
> It lists the files and asks first; `./project.sh clean --force` does not ask.
> Other Docker projects keep their containers and volumes, but images they
> share with the environment are removed as well.

## Troubleshooting

### Starting

**`Compose plugin is not installed`, or `docker: unknown command: docker compose`.**
Install the [Compose plugin](https://docs.docker.com/compose/install/linux/)
and check it with `docker compose version`. The old `docker-compose` command
is not enough.

**`permission denied while trying to connect to the docker API`.** Your user
may not use Docker. Add it to the `docker` group and log in again, see
[Docker's post-installation steps](https://docs.docker.com/engine/install/linux-postinstall/).

**`failed to connect to the docker API`.** Docker is not running. Start it,
e.g. with `sudo systemctl start docker`.

**`Usage: ./project.sh {start|clean}`.** The function is missing or
misspelled. The usage lists the ones of the environment.

**`start` stopped halfway.** It ends at the first error, which is the last
message. Solve that and run `./project.sh start` again. It keeps existing
files, so some steps of the first run may be left out, e.g. the packages that
are installed along with a new `composer.json`, or the SDK once
`sdk/cmdline-tools/latest` exists. Remove those files, or everything with
`./project.sh clean`, to run the steps again.

**Building the image takes long, or fails while it downloads packages.** The
Debian packages come from [snapshot.debian.org](https://snapshot.debian.org/),
which is slower than the usual mirrors. Downloads are tried again up to ten
times; run `./project.sh start` once more if that is not enough.

**A Debian package is outdated.** All of them are as of the day in `SNAPSHOT`
in the `Dockerfile`, security updates included. Raise the day there and
rebuild the image with `docker compose build`.

### Ports

**`Bind for 0.0.0.0:80 failed: port is already allocated`.** Another
environment or program uses the port. Stop the other environment with
`docker compose stop` in its directory, or start this one on ports of its own:

```sh
PORT_BASE=9000 ./project.sh start
```

**`PORT_BASE must be a number from 1024 to 65534`.** Choose a number in that
range. For the labs it ends at 65532, as they use four ports in a row.

**`docker-compose.yml was made with the default ports, not with PORT_BASE=9000`**
(or with another `PORT_BASE`). The ports are set when `docker-compose.yml` is
generated. Leave `PORT_BASE` out to go on with the ones it has.
`./project.sh clean` lets you start over with others, but removes your files
and databases too.

### Cleaning

**`clean removes the files of the current directory, so run it in the one of project.sh`.**
Change to the directory of the environment first; nothing was removed.

**`Nothing removed: run ./project.sh clean --force`.** Without a terminal, as
in a script, `clean` can't ask you. `--force` removes everything without
asking.

**An image of another project is gone after `clean`.** It removes all images
the environment uses, also shared ones such as `mariadb` or `wordpress`.
Docker pulls them again when they are needed, but images you built yourself
have to be built again.

### Graphics, sound and the emulator

**`services.bevy.devices must be a array`** (or `godot`, `heaps`, `ocaml`).
`docker-compose.yml` comes from an older `project.sh`, on a host without
`/dev/dri` and `/dev/snd`, such as many virtual machines and servers. Remove
`docker-compose.yml` and run `./project.sh start` again. A window still needs
an X server.

**`NVIDIA GPU found, but NVIDIA Container Toolkit is not installed`.** Only a
warning: the container uses another GPU or software rendering. Install the
[toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html),
remove `docker-compose.yml` and run `./project.sh start` again to use it.

**`error gathering device information while adding custom device "/dev/kvm"`.**
`android-dev` and `reactnative-dev` need hardware virtualization: enable it in
the BIOS or UEFI of the host, or nested virtualization in a virtual machine.

**`Install mate-terminal to be able to start this development environment!`**
`android-dev` and `reactnative-dev` run the emulator in it. On Debian and
Ubuntu install the `mate-terminal` package.

### Single environments

**`Script runs only on GNU/Linux OS`, or `This script works only on GNU/Linux
systems`.** `bevy-dev`, `godot-dev`, `heaps-dev`,
`ocaml-dev` and `reactnative-dev` need it, with glibc: Alpine Linux does not
count.

**`Joomla is not installed after 3 minutes`.** See what it is waiting for with
`docker compose logs joomla` in `joomla-dev`.

**`Error: Library "core" not found`** in `ocaml-dev`. opam's packages are found
in a login shell: `docker compose run --rm ocaml bash -lc "cd helloworld && dune build"`.

## Continuous integration

CI runs [ShellCheck](https://www.shellcheck.net/) on every `project.sh` on
every push and pull request, see
[.github/workflows/ci.yml](.github/workflows/ci.yml). `gh act` runs the same
job on localhost in `aljazmc/actions-debian` (see `.actrc`).

## Contributing

Bug reports, ideas and pull requests are welcome, see
[CONTRIBUTING.md](CONTRIBUTING.md).

## License

The scripts are licensed under the [MIT License](LICENSE). The environments
download and run third-party software under its own licenses, which each
environment's `README.md` lists.
