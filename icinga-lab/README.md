# icinga-lab

Monitoring lab: a WordPress site monitored with [Icinga](https://icinga.com) and visualized in [Grafana](https://grafana.com).

## Usage

```sh
./project.sh start     # install WordPress, start the monitoring and Grafana
./project.sh traffic   # request WordPress pages for a few minutes, to have something to look at
./project.sh clean     # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`<name>` is the name of the directory that contains `project.sh`, e.g. `icinga-lab` (`PROJECT_NAME` in `project.sh`).

| Service    | URL                   | Credentials         |
| ---------- | --------------------- | ------------------- |
| WordPress  | http://localhost      | `<name>` / `<name>` |
| Grafana    | http://localhost:3000 | `<name>` / `<name>` |
| Icinga Web | http://localhost:8081 | `<name>` / `<name>` |
| phpMyAdmin | http://localhost:8080 | `root` / `<name>`   |

To run it next to another environment, choose other ports with `PORT_BASE=9000 ./project.sh start`: the site on 9000, phpMyAdmin on 9001, Grafana on 9002 and Icinga Web on 9003. `docker-compose.yml` keeps them, so you need `PORT_BASE` only the first time.

`./project.sh start`:

1. generates `docker-compose.yml` and the configuration in `config/`
2. starts the services; WordPress starts once its database is ready
3. installs WordPress in `wordpress/` and adds 20 sample posts

Icinga consists of several services:

- `icinga`: Icinga 2 (`ICINGA_VERSION` in `project.sh`), which runs the checks
- `icinga-redis`, `icingadb` and `icinga-db`: pass on the results and keep them, in a MariaDB 11.8 of their own
- `icinga-web`: the web interface, which can also send commands, e.g. *Check Now*
- `influxdb`: InfluxDB 2, where Icinga 2 writes the performance data for Grafana

`config/icinga/icinga2.conf` is the whole configuration of Icinga 2. It checks the `WordPress` host every 30 seconds, with these services:

- `Home page` and `Login page`: response code, time and size of the home page and `wp-login.php`
- `Apache`: requests, traffic and workers from Apache's `server-status` page, with the plugin `config/icinga/check_apache_status`
- `MariaDB`: status, queries, connections and more of MariaDB

Run `docker compose restart icinga` after changing it. `config/apache/status.conf` enables Apache's `server-status` page for the Docker networks only. As Docker forwards published ports through its network, it is reachable from the host too.

Grafana gets the data source and the `WordPress` dashboard, which is also its home dashboard, from `config/grafana/`. The host and services in Icinga Web link to Grafana. The files are generated on the first start and not overwritten afterwards, so you can change them.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you.

## License

Icinga 2 and Icinga Web are licensed under the [GNU General Public License v3.0](https://github.com/Icinga/icinga2/blob/master/LICENSE.md), Icinga DB under the [GNU General Public License v2.0](https://github.com/Icinga/icingadb/blob/main/LICENSE), InfluxDB 2 under the [MIT License](https://github.com/influxdata/influxdb/blob/main-2.x/LICENSE) and Grafana under the [GNU Affero General Public License v3.0](https://github.com/grafana/grafana/blob/main/LICENSE). WordPress is licensed underthe [GNU General Public License, version 2 or later](https://wordpress.org/about/license/).
