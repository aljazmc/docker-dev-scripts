# joomla-dev

Dockerized development environment for the [Joomla!](https://www.joomla.org) content management system with MariaDB.

## Usage

```sh
./project.sh start      # install Joomla and start the services
./project.sh autoload   # regenerate the optimized Composer autoloader
./project.sh clean      # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`<name>` is the name of the directory that contains `project.sh`, e.g. `joomla-dev` (`PROJECT_NAME` in `project.sh`). Joomla requires an administrator password of at least 12 characters, so it is `<name>-password`.

| Service       | URL                            | Credentials                  |
| ------------- | ------------------------------ | ---------------------------- |
| Joomla        | http://localhost               |                              |
| Administrator | http://localhost/administrator | `<name>` / `<name>-password` |
| phpMyAdmin    | http://localhost:8080          | `root` / `<name>`            |

To run it next to another environment, choose other ports with `PORT_BASE=9000 ./project.sh start`: the site on 9000 and phpMyAdmin on 9001. `docker-compose.yml` keeps them, so you need `PORT_BASE` only the first time.

On the first run `./project.sh start`:

1. generates `composer.json` with PHPUnit and PHP_CodeSniffer, `phpunit.xml` and `phpcs.xml` (PSR-12) for your code in `src/` and `tests/`
2. starts the services; once the database is ready, the official `joomla` image copies Joomla into this directory and installs it
3. waits until the installation is finished

The tool containers (`composer` and `phpunit`) run only when you call them with `docker compose run --rm <service>`; `docker compose up -d` does not start them, as they are in the `tools` profile. For example:

```sh
docker compose run --rm phpunit
docker compose run --rm composer exec phpcs
docker compose exec joomla php cli/joomla.php list
```

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you. `clean` makes `configuration.php`, which Joomla makes read-only, writable before removing it.

## License

Joomla! is free and open-source software licensed under the [GNU General Public License, version 2 or later](https://docs.joomla.org/Joomla_Licenses).
