# checkmk-lab

Monitoring lab: a WordPress site monitored with [Checkmk](https://checkmk.com) and visualized in [Grafana](https://grafana.com).

## > Usage

```
./project.sh start      # install WordPress, start the monitoring and Grafana
./project.sh traffic    # request WordPress pages for a few minutes, to have something to look at
./project.sh clean      # remove the containers, images, volumes and all files here, after asking (--force: without)
```

`<name>` below stands for `PROJECT_NAME` in `project.sh`: the name of the directory that contains `project.sh`, e.g. `checkmk-lab`.

| Service    | URL                   | Credentials           |
| ---------- | --------------------- | --------------------- |
| WordPress  | http://localhost      | `<name>` / `<name>`   |
| Grafana    | http://localhost:3000 | `<name>` / `<name>`   |
| Checkmk    | http://localhost:8081 | `cmkadmin` / `<name>` |
| phpMyAdmin | http://localhost:8080 | `root` / `<name>`     |

`PORT_BASE=9000 ./project.sh start` uses other ports, to run next to another environment: the site on 9000, phpMyAdmin on 9001, Grafana on 9002 and Checkmk on 9003. `docker-compose.yml` keeps them, so later calls need no `PORT_BASE`.

`./project.sh start` generates `docker-compose.yml` and the configuration in `config/`, starts the services, installs WordPress in `wordpress/` and adds 20 sample posts. The services wait for the database's health check, so no fixed delays are needed.

Checkmk Community (`CHECKMK_VERSION` in `project.sh`) runs in a single container. Once its REST API answers, `config/checkmk/setup.py` adds the `WordPress` host, finds its services and activates the changes:

* `Home page` and `Login page` - response code and time of the home page and `wp-login.php`
* `Apache wordpress:80 Status` - requests, traffic and workers from Apache's `server-status` page
* `MySQL ...` - status, sessions, connections, InnoDB I/O and database sizes of MariaDB

Checkmk usually reads Apache and MariaDB from an agent on their host. Here it runs `config/checkmk/agent.py` instead, which asks both over the network and prints what an agent would. The checks run every minute, so the graphs take about four minutes to fill.

`config/apache/status.conf` enables Apache's `server-status` page for the Docker networks only. As Docker forwards published ports through its network, it is reachable from the host too.

Grafana gets the data source and the `WordPress` dashboard, which is also its home dashboard, from `config/grafana/`. It uses the [Checkmk plugin](https://grafana.com/grafana/plugins/checkmk-cloud-datasource/) and the Checkmk user `grafana`, which can only read. The plugin delivers metrics, not states: whether a service is up is shown in Checkmk. The files are generated on the first start and not overwritten afterwards, so you can change them.

On GNU/Linux `project.sh` adds your user and group id to the containers in `docker-compose.yml`, so the files they create in this directory are owned by you.

## > License

Checkmk Community is licensed under the [GNU General Public License v2.0](https://github.com/Checkmk/checkmk/blob/master/COPYING), Grafana under the [GNU Affero General Public License v3.0](https://github.com/grafana/grafana/blob/main/LICENSE) and the Checkmk plugin for Grafana under the [Apache License 2.0](https://github.com/Checkmk/grafana-checkmk-datasource/blob/main/LICENSE). WordPress is licensed underthe [GNU General Public License, version 2 or later](https://wordpress.org/about/license/).
