# haskell-dev

Dockerized development environment for [Haskell](https://www.haskell.org) with [Stack](https://docs.haskellstack.org).

## Usage

```sh
./project.sh start   # build the image, generate helloworld.hs if it is missing, compile and run it
./project.sh clean   # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`./project.sh start`:

1. generates `docker-compose.yml` and `helloworld.hs`, a "Hello, World!" program
2. compiles it with `stack ghc`
3. runs it in the `haskell` container and prints the container's environment variables

Existing files are not overwritten, so you can develop your own project in their place.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you.

## Image

Based on `debian:13.8` with `haskell-stack` and `g++`. On the first run Stack downloads GHC into `.stack/` in this directory.

A shell in the container, with this directory as the home directory:

```sh
docker compose run --rm haskell bash
```

## License

GHC is free and open-source software licensed under a [BSD-style license](https://gitlab.haskell.org/ghc/ghc/-/blob/master/LICENSE), Stack under the [BSD 3-Clause License](https://github.com/commercialhaskell/stack/blob/master/LICENSE).
