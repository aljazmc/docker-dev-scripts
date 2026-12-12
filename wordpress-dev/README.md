# wordpress-dev

Dockerized development environment for [WordPress](https://wordpress.org) themes and plugins, with MariaDB, PHP 8.4, Node.js and the WordPress coding standards.

## Usage

```sh
./project.sh start      # generate the project, install the dependencies, start and install WordPress
./project.sh autoload   # regenerate the optimized Composer autoloader
./project.sh clean      # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`<name>` is the name of the directory that contains `project.sh`, e.g. `wordpress-dev` (`PROJECT_NAME` in `project.sh`).

| Service        | URL                       | Credentials         |
| -------------- | ------------------------- | ------------------- |
| WordPress      | http://localhost          | `<name>` / `<name>` |
| Administration | http://localhost/wp-admin | `<name>` / `<name>` |
| phpMyAdmin     | http://localhost:8080     | `root` / `<name>`   |

To run it next to another environment, choose other ports with `PORT_BASE=9000 ./project.sh start`: the site on 9000 and phpMyAdmin on 9001. `docker-compose.yml` keeps them, so you need `PORT_BASE` only the first time.

On the first run (no `src/` yet) `./project.sh start`:

1. creates the theme structure `src/{assets/{ts,scss,fonts,img},parts,patterns,styles,templates}` and `tests/{ts,php}`
2. runs `yarn init` (and removes the `README.md`, `.git`, `.editorconfig` and `.gitattributes` it would add, if they did not exist before)
3. writes `composer.json` and `phpunit.xml`, and installs PHP_CodeSniffer with the [WordPress coding standards](https://github.com/WordPress/WordPress-Coding-Standards), PHPCompatibilityWP, VariableAnalysis, PHPUnit and PHPUnit Watcher. `phpcs.xml` is copied from the WPCS sample.

On later runs it runs `composer install` and `yarn install` instead. It then starts WordPress, which copies its files into this directory, and installs it with WP-CLI. The site starts once the database is ready.

The tool containers (`composer`, `node`, `php`, `phpdoc`, `phpunit`, `phpunit-watcher` and `wpcli`) run only when you call them with `docker compose run --rm <service>`; `docker compose up -d` does not start them, as they are in the `tools` profile. For example:

```sh
docker compose run --rm phpunit
docker compose run --rm phpunit-watcher watch
docker compose run --rm composer exec phpcs
docker compose run --rm node yarn add -D sass
docker compose run --rm wpcli wp plugin list
```

`PHP_VERSION` in `project.sh` sets the PHP version of all PHP images (`wordpress:php8.4-apache`, `wordpress:cli-php8.4`, `php:8.4-fpm-alpine`) and of Composer's dependency resolution.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you.

## License

WordPress is free and open-source software licensed under the [GNU General Public License, version 2 or later](https://wordpress.org/about/license/). The WordPress coding standards are licensed under the [MIT License](https://github.com/WordPress/WordPress-Coding-Standards/blob/develop/LICENSE).
