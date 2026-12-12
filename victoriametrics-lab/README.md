# victoriametrics-lab

Monitoring lab: a WordPress site monitored with [VictoriaMetrics](https://victoriametrics.com) and visualized in [Grafana](https://grafana.com).

## Usage

```sh
./project.sh start     # install WordPress, start the monitoring and Grafana
./project.sh traffic   # request WordPress pages for a few minutes, to have something to look at
./project.sh clean     # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`<name>` is the name of the directory that contains `project.sh`, e.g. `victoriametrics-lab` (`PROJECT_NAME` in `project.sh`).

| Service         | URL                        | Credentials         |
| --------------- | -------------------------- | ------------------- |
| WordPress       | http://localhost           | `<name>` / `<name>` |
| Grafana         | http://localhost:3000      | `<name>` / `<name>` |
| VictoriaMetrics | http://localhost:8428/vmui |                     |
| phpMyAdmin      | http://localhost:8080      | `root` / `<name>`   |

To run it next to another environment, choose other ports with `PORT_BASE=9000 ./project.sh start`: the site on 9000, phpMyAdmin on 9001, Grafana on 9002 and VictoriaMetrics on 9003. `docker-compose.yml` keeps them, so you need `PORT_BASE` only the first time.

`./project.sh start`:

1. generates `docker-compose.yml` and the configuration in `config/`
2. starts the services; WordPress starts once its database is ready
3. installs WordPress in `wordpress/` and adds 20 sample posts

The single-node VictoriaMetrics scrapes the same exporters as `prometheus-lab` every 15 seconds:

- `blackbox-exporter`: availability, HTTP status and response time of the home page and `wp-login.php`
- `apache-exporter`: requests, traffic and workers from Apache's `server-status` page
- `mysqld-exporter`: status, queries and connections of MariaDB

`config/apache/status.conf` enables Apache's `server-status` page for the Docker networks only. As Docker forwards published ports through its network, it is reachable from the host too. Grafana queries VictoriaMetrics through its Prometheus-compatible API, so the dashboard is the same as in `prometheus-lab`.

Grafana gets the data source and the `WordPress` dashboard, which is also its home dashboard, from `config/grafana/`. `config/victoriametrics/scrape.yml` holds the scrape targets, in the Prometheus format. The files are generated on the first start and not overwritten afterwards, so you can change them.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you.

## License

VictoriaMetrics and the Prometheus exporters are licensed under the [Apache License 2.0](https://github.com/VictoriaMetrics/VictoriaMetrics/blob/master/LICENSE), Grafana under the [GNU Affero General Public License v3.0](https://github.com/grafana/grafana/blob/main/LICENSE). WordPress is licensed under the [GNU General Public License, version 2 or later](https://wordpress.org/about/license/).
