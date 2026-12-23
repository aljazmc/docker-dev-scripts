# moodle-dev

Dockerized development environment for the [Moodle](https://moodle.org) learning management system with MariaDB.

## Usage

```sh
./project.sh start      # generate the project, install Moodle and start the services
./project.sh autoload   # regenerate the optimized Composer autoloader
./project.sh clean      # remove the containers, images, volumes and all files here
```

`<name>` is the name of the directory that contains `project.sh`, e.g. `moodle-dev` (`PROJECT_NAME` in `project.sh`).

| Service    | URL                   | Credentials         |
| ---------- | --------------------- | ------------------- |
| Moodle     | http://localhost      | `<name>` / `<name>` |
| phpMyAdmin | http://localhost:8080 | `root` / `<name>`   |

To run it alongside another environment, choose other ports with `PORT_BASE=9000 ./project.sh start`: the site on 9000 and phpMyAdmin on 9001. `docker-compose.yml` records them, so `PORT_BASE` is needed only on the first start.

On the first run (no `composer.json` yet) `./project.sh start`:

1. generates the Composer-managed Moodle 5.3 project from `moodle/moodle`, with [moodle-cs](https://github.com/moodlehq/moodle-cs) (PHP_CodeSniffer rules for Moodle) and Moodle's own PHPUnit tooling
2. writes `config.php`, with development settings and those of PHPUnit
3. starts the services and, once the database is ready, installs Moodle into it, which takes a few minutes

On subsequent runs it runs `composer install` instead, and installs Moodle only into an empty database.

The services run in [`moodlehq/moodle-php-apache`](https://github.com/moodlehq/moodle-php-apache), MoodleHQ's image for developing Moodle, with every PHP extension Moodle uses, Composer and Node.js. Moodle serves the site from `public/`, so its code, `config.php` and the data folder `moodledata/` are out of the web server's reach. The `cron` service runs Moodle's scheduled and ad hoc tasks every minute.

The tool containers (`composer` and `phpunit`) run only when you call them with `docker compose run --rm <service>`; `docker compose up -d` does not start them, as they are in the `tools` profile. The first `phpunit` run installs Moodle's test site, with its own tables and `phpunitdata/`, which takes a few minutes. For example:

```sh
docker compose run --rm phpunit public/lib/tests/text_test.php
docker compose run --rm composer exec phpcs -- public/local/<plugin>
docker compose exec -u "$(id -u)" moodle php admin/cli/purge_caches.php
docker compose exec -u "$(id -u)" moodle npx grunt amd --root=public/local/<plugin>
```

Plugins go into their type's folder under `public/`, such as `public/local/<plugin>` or `public/theme/<theme>`.

On GNU/Linux the tool containers run with your user and group id, and the web server with them, so the files they create are owned by you.

## License

Moodle is free and open-source software licensed under the [GNU General Public License, version 3 or later](https://docs.moodle.org/dev/License).
