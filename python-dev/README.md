# python-dev

Dockerized development environment for [Python](https://www.python.org).

## Usage

```sh
./project.sh start   # build the image, generate hello.py if it is missing, compile and run it
./project.sh clean   # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`./project.sh start`:

1. generates `docker-compose.yml` and `hello.py`, a "Hello, world!" program
2. compiles it to `hello.pyc`
3. runs it in the `python` container and prints the container's environment variables

Existing files are not overwritten, so you can develop your own project in their place.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you.

## Image

Based on `debian:13.8` with `python3`. For a web project with a database see `django-dev`.

A shell in the container, with this directory as the home directory:

```sh
docker compose run --rm python bash
```

## License

Python is free and open-source software licensed under the [Python Software Foundation License](https://docs.python.org/3/license.html).
