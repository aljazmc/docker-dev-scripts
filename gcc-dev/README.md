# gcc-dev

Dockerized development environment for C with [GCC](https://gcc.gnu.org).

## Usage

```sh
./project.sh start   # build the image, generate main.c if it is missing, compile and run it
./project.sh clean   # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`./project.sh start`:

1. generates `docker-compose.yml` and `main.c`, a "Hello world!" program
2. compiles it to `main`
3. runs it in the `gcc` container and prints the container's environment variables

Existing files are not overwritten, so you can develop your own project in their place.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you.

## Image

Based on `debian:13.8` with `gcc` and `libc6-dev`.

A shell in the container, with this directory as the home directory:

```sh
docker compose run --rm gcc bash
```

## License

GCC is free software licensed under the [GNU General Public License, version 3 or later](https://gcc.gnu.org/onlinedocs/gcc/Copying.html), with the [GCC Runtime Library Exception](https://www.gnu.org/licenses/gcc-exception-3.1.html) for the runtime libraries.
