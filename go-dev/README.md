# go-dev

Dockerized development environment for [Go](https://go.dev).

## Usage

```sh
./project.sh start   # build the image, generate main.go if it is missing, build and run it
./project.sh clean   # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`./project.sh start`:

1. generates `docker-compose.yml` and `main.go`, a "Hello World!" program
2. builds it with `go build`
3. runs it in the `go` container and prints the container's environment variables

Existing files are not overwritten, so you can develop your own project in their place.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you.

## Image

Based on `debian:13.8` with Debian's `golang` package.

A shell in the container, with this directory as the home directory:

```sh
docker compose run --rm go bash
```

## License

Go is free and open-source software licensed under the [BSD 3-Clause License](https://go.dev/LICENSE).
