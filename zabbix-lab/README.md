# zabbix-lab

Monitoring lab: a WordPress site monitored with [Zabbix](https://www.zabbix.com) and visualized in [Grafana](https://grafana.com).

## Usage

```sh
./project.sh start     # install WordPress, start the monitoring and Grafana
./project.sh traffic   # request WordPress pages for a few minutes, to have something to look at
./project.sh clean     # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`<name>` is the name of the directory that contains `project.sh`, e.g. `zabbix-lab` (`PROJECT_NAME` in `project.sh`).

| Service    | URL                   | Credentials         |
| ---------- | --------------------- | ------------------- |
| WordPress  | http://localhost      | `<name>` / `<name>` |
| Grafana    | http://localhost:3000 | `<name>` / `<name>` |
| Zabbix     | http://localhost:8081 | `Admin` / `zabbix`  |
| phpMyAdmin | http://localhost:8080 | `root` / `<name>`   |

To run it next to another environment, choose other ports with `PORT_BASE=9000 ./project.sh start`: the site on 9000, phpMyAdmin on 9001, Grafana on 9002 and Zabbix on 9003. `docker-compose.yml` keeps them, so you need `PORT_BASE` only the first time.

`./project.sh start`:

1. generates `docker-compose.yml` and the configuration in `config/`
2. starts the services; WordPress starts once its database is ready
3. installs WordPress in `wordpress/` and adds 20 sample posts
4. adds WordPress to Zabbix

Zabbix (`ZABBIX_VERSION` in `project.sh`) stores its data in its own MariaDB 11.8 (`zabbix-db`), as it does not support the newest MariaDB that WordPress uses. Once its API answers, `config/zabbix/setup.php` adds the `WordPress` host:

- the `Apache by HTTP` template: requests, traffic and workers from Apache's `server-status` page
- the `MySQL by Zabbix agent 2` template: status, queries, connections and more of MariaDB, collected by `zabbix-agent`
- the `WordPress` web scenario: response code and time of the home page and `wp-login.php` every 30 seconds, with the trigger *WordPress is not available*

It also disables the default `Zabbix server` host, which expects an agent on 127.0.0.1. `config/apache/status.conf` enables Apache's `server-status` page for the Docker networks only. As Docker forwards published ports through its network, it is reachable from the host too.

Grafana gets the data source and the `WordPress` dashboard, which is also its home dashboard, from `config/grafana/`. Grafana uses the [Zabbix plugin](https://grafana.com/grafana/plugins/alexanderzobnin-zabbix-app/). The files are generated on the first start and not overwritten afterwards, so you can change them.

On GNU/Linux the containers that write to this directory run with your user and group id, so the files they create are owned by you.

## License

Zabbix is licensed under the [GNU Affero General Public License v3.0](https://www.zabbix.com/license), Grafana under the [GNU Affero General Public License v3.0](https://github.com/grafana/grafana/blob/main/LICENSE) and the Zabbix plugin for Grafana under the [Apache License 2.0](https://github.com/grafana/grafana-zabbix/blob/main/LICENSE). WordPress is licensed under the [GNU General Public License, version 2 or later](https://wordpress.org/about/license/).
