# docker-dev-scripts

[![license: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![Docker: Compose plugin](https://img.shields.io/badge/Docker-Compose%20plugin-2496ed?logo=docker&logoColor=white)](#requirements)
[![host needs: only Bash + Docker; files stay yours](https://img.shields.io/badge/host%20needs-only%20Bash%20%2B%20Docker%3B%20files%20stay%20yours-555555)](#requirements)
[![base images: Debian 13.8 + official images](https://img.shields.io/badge/base%20images-Debian%2013.8%20%2B%20official%20images-a81d33?logo=debian&logoColor=white)](#how-it-works)
[![languages: C · Go · Haskell · Java · Node.js · OCaml · Python · Rust](https://img.shields.io/badge/languages-C%20%C2%B7%20Go%20%C2%B7%20Haskell%20%C2%B7%20Java%20%C2%B7%20Node.js%20%C2%B7%20OCaml%20%C2%B7%20Python%20%C2%B7%20Rust-0a7bbb)](#environments)
[![mobile: Kotlin Compose · React Native](https://img.shields.io/badge/mobile-Kotlin%20Compose%20%C2%B7%20React%20Native-3ddc84?logo=android&logoColor=white)](#environments)
[![games: Bevy · Godot 4.8 C# · Heaps](https://img.shields.io/badge/games-Bevy%20%C2%B7%20Godot%204.8%20C%23%20%C2%B7%20Heaps-478cbf)](#environments)
[![web: Django · Drupal 12 · Joomla · LAMP · Laravel · WordPress](https://img.shields.io/badge/web-Django%20%C2%B7%20Drupal%2012%20%C2%B7%20Joomla%20%C2%B7%20LAMP%20%C2%B7%20Laravel%20%C2%B7%20WordPress-0a7bbb)](#environments)
[![databases: MariaDB 13.1 · PostgreSQL 19](https://img.shields.io/badge/databases-MariaDB%2013.1%20%C2%B7%20PostgreSQL%2019-003545?logo=mariadb&logoColor=white)](#environments)
[![PHP: 8.5 · 8.6](https://img.shields.io/badge/PHP-8.5%20%C2%B7%208.6-777bb4?logo=php&logoColor=white)](#environments)
[![extras: X11 for games · KVM for Android](https://img.shields.io/badge/extras-X11%20for%20games%20%C2%B7%20KVM%20for%20Android-d97706)](#requirements)
[![run: ./project.sh start](https://img.shields.io/badge/run-.%2Fproject.sh%20start-333333?logo=gnubash&logoColor=white)](#usage)
[![lint: ShellCheck](https://img.shields.io/badge/lint-ShellCheck-4b5563)](CONTRIBUTING.md)
[![Conventional Commits: 1.0.0](https://img.shields.io/badge/Conventional%20Commits-1.0.0-fe5196?logo=conventionalcommits&logoColor=white)](CONTRIBUTING.md#commits)
[![Last commit](https://img.shields.io/github/last-commit/aljazmc/docker-dev-scripts?logo=github&logoColor=white)](https://github.com/aljazmc/docker-dev-scripts/commits/main)

**Development environments in Docker, one command each.** Pick one of 19, for
languages, mobile apps, games and the web. `./project.sh start` builds it,
generates a working example and runs it. Your system needs nothing but Docker.

## Quick start

```sh
git clone https://github.com/aljazmc/docker-dev-scripts.git
cd docker-dev-scripts/node-dev   # or any other environment
./project.sh start
```

Then put your own project in place of the example, and run `./project.sh start`
again: it keeps the files that exist. On GNU/Linux, all of them belong to you, not
to root.

## Requirements

| You need | For |
| --- | --- |
| Bash and [Docker](https://docs.docker.com/engine/install/) with the [Compose plugin](https://docs.docker.com/compose/install/linux/) | every environment |
| GNU/Linux with glibc | the mobile and game environments, and `ocaml-dev` |
| An X server | `bevy-dev`, `godot-dev`, `heaps-dev`, `android-dev` and `reactnative-dev`, which open windows |
| `/dev/kvm` and `mate-terminal` | `android-dev` and `reactnative-dev`, for the emulator |

## Environments

The `README.md` of each environment has its URLs, passwords and other commands.

| Environment | What's inside | What `start` does |
| --- | --- | --- |
| **Languages** | | |
| [gcc-dev](gcc-dev/) | C with GCC | compiles and runs `main.c` |
| [go-dev](go-dev/) | Go | builds and runs `main.go` |
| [haskell-dev](haskell-dev/) | Haskell, Stack | compiles and runs `helloworld.hs` |
| [java-dev](java-dev/) | Java (OpenJDK) | compiles and runs `HelloWorld.java` |
| [node-dev](node-dev/) | Node.js, Yarn | creates `package.json`, or installs its packages |
| [ocaml-dev](ocaml-dev/) | OCaml, opam, Dune | builds and runs a Dune project |
| [python-dev](python-dev/) | Python | compiles and runs `hello.py` |
| [rust-dev](rust-dev/) | Rust | compiles and runs `hello.rs` |
| **Mobile** | | |
| [android-dev](android-dev/) | Kotlin, Jetpack Compose | builds an app and runs it in the emulator |
| [reactnative-dev](reactnative-dev/) | React Native for Android | builds an app and runs it in the emulator |
| **Games** | | |
| [bevy-dev](bevy-dev/) | Bevy, Rust | builds and runs a game |
| [godot-dev](godot-dev/) | Godot 4.8, C# | builds and runs a game |
| [heaps-dev](heaps-dev/) | Heaps, Haxe, HashLink | builds and runs a game |
| **Web** | | |
| [django-dev](django-dev/) | Django, PostgreSQL, Adminer | creates a project and serves it |
| [drupal-dev](drupal-dev/) | Drupal 12, MariaDB, phpMyAdmin | installs Drupal with Composer |
| [joomla-dev](joomla-dev/) | Joomla, MariaDB, phpMyAdmin | installs Joomla, PHPUnit and PHP_CodeSniffer |
| [lamp-dev](lamp-dev/) | Apache, PHP 8.6, MariaDB, phpMyAdmin | creates a PHP project and serves it |
| [laravel-dev](laravel-dev/) | Laravel, MariaDB, phpMyAdmin, Node.js | creates a project, builds its assets and serves it |
| [wordpress-dev](wordpress-dev/) | WordPress, MariaDB, phpMyAdmin, Node.js | installs WordPress for developing themes |

Looking for monitoring with Zabbix, Prometheus and others? It has moved to
[docker-lab-scripts](https://github.com/aljazmc/docker-lab-scripts).

## Usage

Run the commands in the directory of the environment.

| Command | What it does |
| --- | --- |
| `./project.sh start` | sets up the environment and runs it |
| `./project.sh clean` | removes it, after asking |
| `./project.sh makebundles` | packs a game for Linux and Windows, and with Godot and Heaps for macOS |
| `./project.sh autoload` | rebuilds Composer's autoloader in `joomla-dev`, `lamp-dev` and `wordpress-dev` |

> [!CAUTION]
> `./project.sh clean` removes **your own files and databases too**: everything in
> the directory of the environment except `project.sh`, `Dockerfile` and `README.md`,
> and its containers, volumes and images. It lists the files and asks first, unless
> you add `--force`. Images that other projects share, such as `mariadb`, go as
> well; Docker downloads them again when needed.

### Ports

The web environments serve the site on http://localhost (Django on port 8000) and
phpMyAdmin or Adminer on http://localhost:8080. The ports are open on `127.0.0.1`
only, so other computers in your network can't reach them.

They all share these ports, so run one at a time, or give the next one ports of
its own, in a row from `PORT_BASE` on:

```sh
PORT_BASE=9000 ./project.sh start   # the site on 9000, phpMyAdmin on 9001
```

`docker-compose.yml` remembers the ports, so you need `PORT_BASE` only the first
time.

## How it works

An environment is a directory with up to three files. Git ignores the rest.

| File | Purpose |
| --- | --- |
| `project.sh` | writes `docker-compose.yml` and the example, installs what they need and runs it |
| `Dockerfile` | builds the image; `joomla-dev` and `wordpress-dev` use ready-made ones |
| `README.md` | describes the environment |

Versions are pinned, so an environment builds the same way next month. Debian
packages come from [snapshot.debian.org](https://snapshot.debian.org/), as of the
day in `SNAPSHOT` in the `Dockerfile`. To update them, set a later day and run
`docker compose build`.

## Troubleshooting

`start` stops at the first error, so the last message is the one to solve. Then
run `./project.sh start` again.

| What you see | What to do |
| --- | --- |
| `Compose plugin is not installed` or `unknown command: docker compose` | Install the [Compose plugin](https://docs.docker.com/compose/install/linux/). The old `docker-compose` is not enough. |
| `permission denied while trying to connect to the docker API` | Add yourself to the `docker` group and log in again, see [Docker's guide](https://docs.docker.com/engine/install/linux-postinstall/). |
| `failed to connect to the docker API` | Start Docker, such as with `sudo systemctl start docker`. |
| `port is already allocated` | Stop what uses the port, or choose others with `PORT_BASE`, see [Ports](#ports). |
| `PORT_BASE must be a number from 1024 to 65534` | Choose a number in that range. |
| `docker-compose.yml was made with …, not with PORT_BASE=…` | The ports are set on the first start. Leave `PORT_BASE` out to keep them, or `clean` and start over. |
| `Nothing removed: run ./project.sh clean --force` | Without a terminal, `clean` can't ask you. `--force` removes everything without asking. |
| The image builds slowly, or a package fails to download | snapshot.debian.org is slow at times. Run `start` again. |
| `services.….devices must be a array` | `docker-compose.yml` comes from an older `project.sh`. Delete it and start again. |
| `NVIDIA GPU found, but NVIDIA Container Toolkit is not installed` | Only a warning. To use the GPU, install the [toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html), delete `docker-compose.yml` and start again. |
| `error gathering device information … "/dev/kvm"` | Enable virtualization in the BIOS or UEFI, or nested virtualization in a virtual machine. |
| `Joomla is not installed after 3 minutes` | Run `docker compose logs joomla` to see what it is waiting for. |
| `Library "core" not found` in `ocaml-dev` | Use a login shell: `docker compose run --rm ocaml bash -lc "cd helloworld && dune build"`. |

**To repeat a first run**, delete what it made. `start` keeps existing files and
skips the steps that belong to them, such as the packages that come with a new
`composer.json`.

## License

The scripts are under the [MIT License](LICENSE). The software they download has
licenses of its own, listed in the `README.md` of each environment.
