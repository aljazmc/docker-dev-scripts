# rust-dev

Dockerized development environment for [Rust](https://www.rust-lang.org).

## Usage

```sh
./project.sh start   # build the image, generate hello.rs if it is missing, compile and run it
./project.sh clean   # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`./project.sh start`:

1. generates `docker-compose.yml` and `hello.rs`, a "Hello World!" program
2. installs the Rust 1.100.1 toolchain with `rustup` (into `.rustup/` and `.cargo/` in this directory) and compiles the program with `rustc`
3. runs it in the `rust` container and prints the container's environment variables

Existing files are not overwritten, so you can develop your own project in their place.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you.

## Image

Based on `debian:13.8` with `rustup` and `build-essential`. For games see `bevy-dev`.

A shell in the container, with this directory as the home directory:

```sh
docker compose run --rm rust bash
```

## License

Rust is free and open-source software dual-licensed under the [MIT License](https://github.com/rust-lang/rust/blob/master/LICENSE-MIT) or the [Apache License 2.0](https://github.com/rust-lang/rust/blob/master/LICENSE-APACHE), at your option.
