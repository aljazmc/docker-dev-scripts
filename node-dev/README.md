# node-dev

Dockerized development environment for [Node.js](https://nodejs.org) with [Yarn](https://yarnpkg.com) through Corepack.

## Usage

```sh
./project.sh start   # build the image, create package.json or install its dependencies
./project.sh clean   # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`./project.sh start`:

1. generates `docker-compose.yml`
2. runs `yarn init -y` if there is no `package.json`, or `yarn install` if there is one
3. prints the container's environment variables

Existing files are not overwritten, so you can develop your own project in their place.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you.

The container uses the host's network (`network_mode: host`), so development servers started in it are reachable on `localhost`.

## Image

Based on `debian:13.8`, with:

- Node.js (`NODE_VERSION`), downloaded from nodejs.org for amd64 or arm64 and verified with the release keys
- Corepack (`COREPACK_VERSION`), which downloads Yarn without asking (`COREPACK_ENABLE_DOWNLOAD_PROMPT=0`)
- ShellCheck

It is the Dockerfile of [aljazmc/node-debian](https://github.com/aljazmc/dockerfiles/tree/main/node/debian), with the Debian packages pinned to a day (`SNAPSHOT`). Arguments that are not a command are passed to `node`, e.g. `docker compose run --rm node hello.js`.

A shell in the container, with this directory as the home directory:

```sh
docker compose run --rm node bash
```

## In use

[aljazmc](https://github.com/aljazmc/aljazmc), a Yarn 4 monorepo of dependency-free TypeScript packages (a formatter, a linter, a monorepo release tool and a test runner), is developed with a `project.sh` built from this one: Docker is its only requirement for development.

## License

Node.js is free and open-source software licensed under the [MIT License](https://github.com/nodejs/node/blob/main/LICENSE), Yarn under the [BSD 2-Clause License](https://github.com/yarnpkg/berry/blob/master/LICENSE.md).
