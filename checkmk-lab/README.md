# checkmk-lab

Monitoring lab: a WordPress site monitored with [Checkmk](https://checkmk.com) and visualized in [Grafana](https://grafana.com).

## Usage

```sh
./project.sh start     # install WordPress, start the monitoring and Grafana
./project.sh traffic   # request WordPress pages for a few minutes, to have something to look at
./project.sh clean     # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`<name>` is the name of the directory that contains `project.sh`, e.g. `checkmk-lab` (`PROJECT_NAME` in `project.sh`).

| Service    | URL                   | Credentials           |
| ---------- | --------------------- | --------------------- |
| WordPress  | http://localhost      | `<name>` / `<name>`   |
| Grafana    | http://localhost:3000 | `<name>` / `<name>`   |
| Checkmk    | http://localhost:8081 | `cmkadmin` / `<name>` |
| phpMyAdmin | http://localhost:8080 | `root` / `<name>`     |

To run it next to another environment, choose other ports with `PORT_BASE=9000 ./project.sh start`: the site on 9000, phpMyAdmin on 9001, Grafana on 9002 and Checkmk on 9003. `docker-compose.yml` keeps them, so you need `PORT_BASE` only the first time.

`./project.sh start`:

1. generates `docker-compose.yml` and the configuration in `config/`
2. starts the services; WordPress starts once its database is ready
3. installs WordPress in `wordpress/` and adds 20 sample posts
4. adds WordPress to Checkmk

Checkmk Community (`CHECKMK_VERSION` in `project.sh`) runs in a single container. Once its REST API answers, `config/checkmk/setup.py` adds the `WordPress` host, finds its services and activates the changes:

- `Home page` and `Login page`: response code and time of the home page and `wp-login.php`
- `Apache wordpress:80 Status`: requests, traffic and workers from Apache's `server-status` page
- `MySQL ...`: status, sessions, connections, InnoDB I/O and database sizes of MariaDB

Checkmk usually reads Apache and MariaDB from an agent on their host. Here it runs `config/checkmk/agent.py` instead, which asks both over the network and prints what an agent would. The checks run every minute, so the graphs take about four minutes to fill.

`config/apache/status.conf` enables Apache's `server-status` page for the Docker networks only. As Docker forwards published ports through its network, it is reachable from the host too.

Grafana gets the data source and the `WordPress` dashboard, which is also its home dashboard, from `config/grafana/`. It uses the [Checkmk plugin](https://grafana.com/grafana/plugins/checkmk-cloud-datasource/) and the Checkmk user `grafana`, which can only read. The plugin delivers metrics, not states: whether a service is up is shown in Checkmk. The files are generated on the first start and not overwritten afterwards, so you can change them.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you.

## License

Checkmk Community is licensed under the [GNU General Public License v2.0](https://github.com/Checkmk/checkmk/blob/master/COPYING), Grafana under the [GNU Affero General Public License v3.0](https://github.com/grafana/grafana/blob/main/LICENSE) and the Checkmk plugin for Grafana under the [Apache License 2.0](https://github.com/Checkmk/grafana-checkmk-datasource/blob/main/LICENSE). WordPress is licensed underthe [GNU General Public License, version 2 or later](https://wordpress.org/about/license/).
