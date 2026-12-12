# laravel-dev

Dockerized development environment for the [Laravel](https://laravel.com) web framework with MariaDB.

## Usage

```sh
./project.sh start   # build the image, generate the project, migrate, build the assets and start the services
./project.sh clean   # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`<name>` is the name of the directory that contains `project.sh`, e.g. `laravel-dev` (`PROJECT_NAME` in `project.sh`).

| Service    | URL                   | Credentials       |
| ---------- | --------------------- | ----------------- |
| Laravel    | http://localhost      |                   |
| phpMyAdmin | http://localhost:8080 | `root` / `<name>` |

To run it next to another environment, choose other ports with `PORT_BASE=9000 ./project.sh start`: the site on 9000 and phpMyAdmin on 9001. `docker-compose.yml` keeps them, so you need `PORT_BASE` only the first time.

`./project.sh start`:

1. generates a project from `laravel/laravel` if there is no `artisan` yet
2. installs the Composer dependencies
3. creates `.env` for the `database` service, with an application key, if it is missing
4. runs the migrations once the database is ready
5. installs the npm packages and builds the frontend assets with Vite
6. starts the services

Existing files are not overwritten, so you can develop your own application in their place.

The tool containers (`composer` and `node`) run only when you call them with `docker compose run --rm <service>`; `docker compose up -d` does not start them, as they are in the `tools` profile. Artisan runs in the `laravel` container. For example:

```sh
docker compose run --rm laravel php artisan make:controller HelloController
docker compose run --rm laravel php artisan test
docker compose run --rm composer require laravel/sanctum
docker compose run --rm node npm run dev
```

`node` uses the host's network, so the Vite development server is reachable on `localhost`.

## Image

`laravel` is built from `php:8.4-apache-trixie` with the `mysqli` and `pdo_mysql` extensions, `mod_rewrite`, the document root in `public/` and PHP's development settings. `PHP_VERSION` in `project.sh` sets the PHP version of the image and of Composer's dependency resolution.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you.

## License

Laravel is free and open-source software licensed under the [MIT License](https://github.com/laravel/framework/blob/master/LICENSE.md).
