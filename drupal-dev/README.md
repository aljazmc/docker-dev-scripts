# drupal-dev

Dockerized development environment for the [Drupal](https://www.drupal.org) content management system with MariaDB.

## Usage

```sh
./project.sh start   # build the image, generate the project, install Drupal and start the services
./project.sh clean   # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`<name>` is the name of the directory that contains `project.sh`, e.g. `drupal-dev` (`PROJECT_NAME` in `project.sh`).

| Service    | URL                   | Credentials         |
| ---------- | --------------------- | ------------------- |
| Drupal     | http://localhost      | `<name>` / `<name>` |
| phpMyAdmin | http://localhost:8080 | `root` / `<name>`   |

Log in at `/user/login`: until you choose another front page, Drupal shows visitors *Access denied*.

To run it next to another environment, choose other ports with `PORT_BASE=9000 ./project.sh start`: the site on 9000 and phpMyAdmin on 9001. `docker-compose.yml` keeps them, so you need `PORT_BASE` only the first time.

On the first run (no `composer.json` yet) `./project.sh start` generates:

- a Composer-managed project from `drupal/recommended-project`, with [Drush](https://www.drush.org) 15 and [Coder](https://www.drupal.org/project/coder) (PHP_CodeSniffer rules for Drupal)
- `install.php`, which installs Drupal with the standard profile and the passwords above
- `phpcs.xml` for `web/modules/custom` and `web/themes/custom`

On later runs it runs `composer install` instead. Once the database is ready, and if it is empty, `install.php` installs the standard profile.

Drush 15 has no command `drush` of its own any more: it adds its commands, such as `dr config:export`, to the one of Drupal. It is a release candidate, as the stable Drush 13 doesn't work with Drupal 12.

Existing files are not overwritten, so you can develop your own project in their place.

Composer, Drupal's command `dr` and PHP_CodeSniffer run in the `drupal` container. For example:

```sh
docker compose run --rm drupal composer require drupal/admin_toolbar
docker compose run --rm drupal dr cache:rebuild
docker compose run --rm drupal phpcs
```

## Image

`drupal` is built from `drupal:12.0.0-php8.5-apache-trixie` with the MariaDB client for Drush, PHP's development settings and OPcache checking for changed files on every request. The project directory is mounted at `/opt/drupal`, so its `web/` is the document root.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you. `clean` makes `web/sites/default`, which Drupal makes read-only, writable before removing it.

## License

Drupal is free and open-source software licensed under the [GNU General Public License, version 2 or later](https://www.drupal.org/about/licensing).
