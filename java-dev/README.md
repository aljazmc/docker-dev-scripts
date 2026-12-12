# java-dev

Dockerized development environment for [Java](https://openjdk.org).

## Usage

```sh
./project.sh start   # build the image, generate HelloWorld.java if it is missing, compile and run it
./project.sh clean   # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`./project.sh start`:

1. generates `docker-compose.yml` and `HelloWorld.java`, a "Hello, World" program
2. compiles it with `javac`
3. runs it in the `java` container and prints the container's environment variables

Existing files are not overwritten, so you can develop your own project in their place.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you.

## Image

Based on `debian:13.8` with `default-jdk` (OpenJDK).

A shell in the container, with this directory as the home directory:

```sh
docker compose run --rm java bash
```

## License

OpenJDK is free and open-source software licensed under the [GNU General Public License, version 2, with the Classpath Exception](https://openjdk.org/legal/gplv2+ce.html).
