#!/bin/bash

set -euo pipefail

## Variables

PROJECT_NAME=$(basename "$PWD") ## PROJECT_NAME = parent directory
PROJECT_UID=$(id -u)
PROJECT_GID=$(id -g)
PROJECT_GROUPS=$({ id -G; stat -c %g /dev/dri/* /dev/kvm /dev/snd/* || true; } 2>/dev/null | tr ' ' '\n' | sort -un \
    | sed "/^0\?$/d; /^$PROJECT_GID$/d" | sed 's/.*/\\n\\1    - "&"/' | tr -d '\n') ## your groups and those of the GPU, KVM and sound devices, as group_add lines for composehack
CHECKMK_VERSION=2.5.0p23
PHP_VERSION=8.4.28
WORDPRESS_VERSION=7.1.5
WPCLI_VERSION=2.12.0

## Functions

generated() {

    find . -mindepth 1 -maxdepth 1 \
        | sed "
            /Dockerfile/d;
            /project.sh/d;
            /README.md/d;
        "

}

confirm() {

    if [[ ! project.sh -ef $0 ]]; then
        echo "clean removes the files of the current directory, so run it in the one of project.sh." >&2
        return 1
    fi

    [[ $1 == --force ]] && return

    echo "clean removes the containers, images and volumes (with the databases) of this environment,"
    echo "and these files in $PWD:"
    generated | sort

    if [[ ! -t 0 ]]; then
        echo "Nothing removed: run ./project.sh clean --force to remove them without being asked." >&2
        return 1
    fi

    read -r -p "Type yes to remove them: "
    [[ $REPLY == yes ]] || { echo "Nothing removed." >&2; return 1; }

}

clean() {

    confirm "${1:-}" || exit 1

    if [[ -f docker-compose.yml ]]; then
        docker compose --profile tools down -v --rmi all --remove-orphans
    fi

    generated | xargs -I {} rm -rf {}

}

ports() {

    ## PORT_BASE=9000 publishes the services on 9000, 9001 and so on, and docker-compose.yml keeps it
    if [[ -f docker-compose.yml ]]; then
        local kept
        kept=$(sed -n 's/^## PORT_BASE=//p' docker-compose.yml)
        if [[ -n ${PORT_BASE:-} && $PORT_BASE != "$kept" ]]; then
            echo "docker-compose.yml was made with ${kept:+PORT_BASE=}${kept:-the default ports}, not with PORT_BASE=$PORT_BASE: change the ports in it, and the line at its top, or start over with ./project.sh clean." >&2
            exit 1
        fi
        PORT_BASE=$kept
    fi

    if [[ -z ${PORT_BASE:-} ]]; then
        SITE_PORT=80
        MYADMIN_PORT=8080
        GRAFANA_PORT=3000
        CHECKMK_PORT=8081
    elif [[ $PORT_BASE =~ ^[1-9][0-9]{3,4}$ ]] && ((PORT_BASE >= 1024 && PORT_BASE <= 65532)); then
        SITE_PORT=$PORT_BASE
        MYADMIN_PORT=$((PORT_BASE + 1))
        GRAFANA_PORT=$((PORT_BASE + 2))
        CHECKMK_PORT=$((PORT_BASE + 3))
    else
        echo "PORT_BASE must be a number from 1024 to 65532, not $PORT_BASE." >&2
        exit 1
    fi

    SITE_URL=http://localhost
    if [[ $SITE_PORT != 80 ]]; then
        SITE_URL=http://localhost:$SITE_PORT
    fi

}

compose() {

    ports

    if [[ ! -f docker-compose.yml ]]; then
        cat << EOF > docker-compose.yml
${PORT_BASE:+## PORT_BASE=$PORT_BASE
}services:
    checkmk:
        image: checkmk/check-mk-community:$CHECKMK_VERSION
        hostname: checkmk
        volumes:
            - checkmk_data:/omd/sites
            - ./config/checkmk:/lab:ro
            - ./config/checkmk/post-create:/docker-entrypoint.d/post-create:ro
        tmpfs:
            - /opt/omd/sites/cmk/tmp:uid=1000,gid=1000
        environment:
            CMK_SITE_ID:            cmk
            CMK_PASSWORD:           $PROJECT_NAME
        healthcheck:
            test: [ CMD, curl, -fsS, -o, /dev/null, "http://127.0.0.1:5000/cmk/check_mk/login.py" ]
            interval: 5s
            timeout: 5s
            retries: 60
        ports:
            - $CHECKMK_PORT:5000

    checkmk-setup:
        image: checkmk/check-mk-community:$CHECKMK_VERSION
        entrypoint: [ /omd/versions/default/bin/python3, /lab/setup.py ]
        volumes:
            - ./config/checkmk:/lab:ro
        environment:
            CHECKMK_API:            http://checkmk:5000/cmk/check_mk/api/1.0
            LAB_PASSWORD:           $PROJECT_NAME
        depends_on:
            checkmk:
                condition: service_healthy
        profiles: [ tools ]

    database:
        image: mariadb:11.8.9-ubi
        volumes:
            - db_data:/var/lib/mysql
        environment:
            MARIADB_ROOT_PASSWORD:  $PROJECT_NAME
            MARIADB_DATABASE:       $PROJECT_NAME
            MARIADB_USER:           $PROJECT_NAME
            MARIADB_PASSWORD:       $PROJECT_NAME
        healthcheck:
            test: [ CMD, healthcheck.sh, --connect, --innodb_initialized ]
            interval: 5s
            timeout: 5s
            retries: 30

    grafana:
        image: grafana/grafana:13.2.6
        volumes:
            - grafana_data:/var/lib/grafana
            - ./config/grafana/provisioning:/etc/grafana/provisioning:ro
            - ./config/grafana/dashboards:/etc/grafana/dashboards:ro
        environment:
            GF_SECURITY_ADMIN_USER:     $PROJECT_NAME
            GF_SECURITY_ADMIN_PASSWORD: $PROJECT_NAME
            GF_SERVER_ROOT_URL:         http://localhost:$GRAFANA_PORT
            GF_DASHBOARDS_DEFAULT_HOME_DASHBOARD_PATH: /etc/grafana/dashboards/wordpress.json
            GF_PLUGINS_PREINSTALL_SYNC: checkmk-cloud-datasource@4.2.1
        ports:
            - $GRAFANA_PORT:3000
        depends_on:
            - checkmk

    myadmin:
        image: phpmyadmin/phpmyadmin:5.2.3
        environment:
            PMA_HOST:               database
            PMA_PORT:               3306
            MYSQL_ROOT_PASSWORD:    $PROJECT_NAME
        ports:
            - $MYADMIN_PORT:80
        depends_on:
            - database

    wordpress:
        image: wordpress:$WORDPRESS_VERSION-php${PHP_VERSION%.*}-apache
        working_dir: /var/www/html
        volumes:
            - ./wordpress:/var/www/html
            - ./config/apache/status.conf:/etc/apache2/conf-enabled/zz-status.conf:ro
        ports:
            - $SITE_PORT:80
${PORT_BASE:+        ## WordPress calls itself by its URL, so Apache listens on that port too
        configs:
            - source: listen
              target: /etc/apache2/conf-enabled/zz-listen.conf
}        environment:
            WORDPRESS_DB_HOST:      database
            WORDPRESS_DB_USER:      $PROJECT_NAME
            WORDPRESS_DB_PASSWORD:  $PROJECT_NAME
            WORDPRESS_DB_NAME:      $PROJECT_NAME
        healthcheck:
            ## the entrypoint writes wp-config.php after copying WordPress
            test: [ CMD, test, -f, /var/www/html/wp-config.php ]
            interval: 2s
            timeout: 5s
            retries: 60
        depends_on:
            database:
                condition: service_healthy

    wpcli:
        image: wordpress:cli-$WPCLI_VERSION-php${PHP_VERSION%.*}
        working_dir: /var/www/html
        command: /bin/sh -c ' \
            wp core is-installed --url="$SITE_URL" || { \
                wp core install \
                --url="$SITE_URL" \
                --title="$PROJECT_NAME" \
                --admin_user="$PROJECT_NAME" \
                --admin_password="$PROJECT_NAME" \
                --admin_email=foo@bar.com \
                --skip-email \
                && wp post generate --count=20; }; '
        volumes_from:
            - wordpress
        environment:
            WORDPRESS_DB_HOST:      database
            WORDPRESS_DB_USER:      $PROJECT_NAME
            WORDPRESS_DB_PASSWORD:  $PROJECT_NAME
            WORDPRESS_DB_NAME:      $PROJECT_NAME
        depends_on:
            wordpress:
                condition: service_healthy
        profiles: [ tools ]

volumes:
    checkmk_data:
    db_data:
    grafana_data:
${PORT_BASE:+
configs:
    listen:
        content: Listen $SITE_PORT
}
EOF
    fi

}

composehack() {

    if ! grep -q "user\:" "docker-compose.yml"; then
        echo "Adding user configuration line to docker-compose.yml for GNU/Linux users."
        sed -i "/working_dir\:/{s@^\( \+\)@\1user\: $PROJECT_UID\:$PROJECT_GID${PROJECT_GROUPS:+\n\1group_add\:$PROJECT_GROUPS}\n\1@}" docker-compose.yml
    fi

}

configapache() {

    mkdir -p config/apache

    if [[ ! -f config/apache/status.conf ]]; then
        cat << 'EOF' > config/apache/status.conf
## mod_status for the exporter, reachable from the Docker networks only
ExtendedStatus On

<Location "/server-status">
    SetHandler server-status
    ## keep the WordPress rewrite rules in .htaccess from taking over
    RewriteEngine Off
    Require ip 127.0.0.1 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16
</Location>
EOF
    fi

}

configgrafana() {

    mkdir -p config/grafana/{dashboards,provisioning/{dashboards,datasources}}

    if [[ ! -f config/grafana/provisioning/datasources/datasources.yml ]]; then
        cat << EOF > config/grafana/provisioning/datasources/datasources.yml
apiVersion: 1

datasources:
    - name: Checkmk
      type: checkmk-cloud-datasource
      uid: checkmk
      access: proxy
      isDefault: true
      jsonData:
          url: http://checkmk:5000/cmk
          ## the Community Edition
          edition: RAW
          username: grafana
      secureJsonData:
          secret: $PROJECT_NAME-automation
EOF
    fi

    if [[ ! -f config/grafana/provisioning/dashboards/dashboards.yml ]]; then
        cat << 'EOF' > config/grafana/provisioning/dashboards/dashboards.yml
apiVersion: 1

providers:
    - name: wordpress
      type: file
      options:
          path: /etc/grafana/dashboards
EOF
    fi

    if [[ ! -f config/grafana/dashboards/wordpress.json ]]; then
        cat << 'EOF' > config/grafana/dashboards/wordpress.json
{
    "uid": "wordpress",
    "title": "WordPress",
    "tags": [
        "wordpress"
    ],
    "timezone": "browser",
    "refresh": "30s",
    "time": {
        "from": "now-30m",
        "to": "now"
    },
    "schemaVersion": 39,
    "panels": [
        {
            "id": 1,
            "type": "stat",
            "title": "Response time (home page)",
            "gridPos": {
                "x": 0,
                "y": 0,
                "w": 6,
                "h": 4
            },
            "datasource": {
                "type": "checkmk-cloud-datasource",
                "uid": "checkmk"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "checkmk-cloud-datasource",
                        "uid": "checkmk"
                    },
                    "requestSpec": {
                        "graph_type": "single_metric",
                        "aggregation": "off",
                        "site": "cmk",
                        "host_name": "WordPress",
                        "service": "Home page",
                        "graph": "response_time",
                        "label": "Home page"
                    },
                    "applyCheckmkMetricColors": false
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "s"
                },
                "overrides": []
            }
        },
        {
            "id": 2,
            "type": "stat",
            "title": "Response time (login page)",
            "gridPos": {
                "x": 6,
                "y": 0,
                "w": 6,
                "h": 4
            },
            "datasource": {
                "type": "checkmk-cloud-datasource",
                "uid": "checkmk"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "checkmk-cloud-datasource",
                        "uid": "checkmk"
                    },
                    "requestSpec": {
                        "graph_type": "single_metric",
                        "aggregation": "off",
                        "site": "cmk",
                        "host_name": "WordPress",
                        "service": "Login page",
                        "graph": "response_time",
                        "label": "Login page"
                    },
                    "applyCheckmkMetricColors": false
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "s"
                },
                "overrides": []
            }
        },
        {
            "id": 3,
            "type": "stat",
            "title": "Apache uptime",
            "gridPos": {
                "x": 12,
                "y": 0,
                "w": 6,
                "h": 4
            },
            "datasource": {
                "type": "checkmk-cloud-datasource",
                "uid": "checkmk"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "checkmk-cloud-datasource",
                        "uid": "checkmk"
                    },
                    "requestSpec": {
                        "graph_type": "single_metric",
                        "aggregation": "off",
                        "site": "cmk",
                        "host_name": "WordPress",
                        "service": "Apache wordpress:80 Status",
                        "graph": "uptime",
                        "label": "Uptime"
                    },
                    "applyCheckmkMetricColors": false
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "s"
                },
                "overrides": []
            }
        },
        {
            "id": 4,
            "type": "stat",
            "title": "MariaDB sessions",
            "gridPos": {
                "x": 18,
                "y": 0,
                "w": 6,
                "h": 4
            },
            "datasource": {
                "type": "checkmk-cloud-datasource",
                "uid": "checkmk"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "checkmk-cloud-datasource",
                        "uid": "checkmk"
                    },
                    "requestSpec": {
                        "graph_type": "single_metric",
                        "aggregation": "off",
                        "site": "cmk",
                        "host_name": "WordPress",
                        "service": "MySQL Sessions MariaDB",
                        "graph": "total_sessions",
                        "label": "Sessions"
                    },
                    "applyCheckmkMetricColors": false
                }
            ]
        },
        {
            "id": 5,
            "type": "timeseries",
            "title": "Response time",
            "gridPos": {
                "x": 0,
                "y": 4,
                "w": 12,
                "h": 8
            },
            "datasource": {
                "type": "checkmk-cloud-datasource",
                "uid": "checkmk"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "checkmk-cloud-datasource",
                        "uid": "checkmk"
                    },
                    "requestSpec": {
                        "graph_type": "single_metric",
                        "aggregation": "off",
                        "site": "cmk",
                        "host_name": "WordPress",
                        "service": "Home page",
                        "graph": "response_time",
                        "label": "Home page"
                    },
                    "applyCheckmkMetricColors": false
                },
                {
                    "refId": "B",
                    "datasource": {
                        "type": "checkmk-cloud-datasource",
                        "uid": "checkmk"
                    },
                    "requestSpec": {
                        "graph_type": "single_metric",
                        "aggregation": "off",
                        "site": "cmk",
                        "host_name": "WordPress",
                        "service": "Login page",
                        "graph": "response_time",
                        "label": "Login page"
                    },
                    "applyCheckmkMetricColors": false
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "s"
                },
                "overrides": []
            }
        },
        {
            "id": 6,
            "type": "timeseries",
            "title": "Apache requests",
            "gridPos": {
                "x": 12,
                "y": 4,
                "w": 12,
                "h": 8
            },
            "datasource": {
                "type": "checkmk-cloud-datasource",
                "uid": "checkmk"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "checkmk-cloud-datasource",
                        "uid": "checkmk"
                    },
                    "requestSpec": {
                        "graph_type": "single_metric",
                        "aggregation": "off",
                        "site": "cmk",
                        "host_name": "WordPress",
                        "service": "Apache wordpress:80 Status",
                        "graph": "requests_per_second",
                        "label": "Requests"
                    },
                    "applyCheckmkMetricColors": false
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "reqps"
                },
                "overrides": []
            }
        },
        {
            "id": 7,
            "type": "timeseries",
            "title": "Apache workers",
            "gridPos": {
                "x": 0,
                "y": 12,
                "w": 12,
                "h": 8
            },
            "datasource": {
                "type": "checkmk-cloud-datasource",
                "uid": "checkmk"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "checkmk-cloud-datasource",
                        "uid": "checkmk"
                    },
                    "requestSpec": {
                        "graph_type": "single_metric",
                        "aggregation": "off",
                        "site": "cmk",
                        "host_name": "WordPress",
                        "service": "Apache wordpress:80 Status",
                        "graph": "busy_workers",
                        "label": "Busy"
                    },
                    "applyCheckmkMetricColors": false
                },
                {
                    "refId": "B",
                    "datasource": {
                        "type": "checkmk-cloud-datasource",
                        "uid": "checkmk"
                    },
                    "requestSpec": {
                        "graph_type": "single_metric",
                        "aggregation": "off",
                        "site": "cmk",
                        "host_name": "WordPress",
                        "service": "Apache wordpress:80 Status",
                        "graph": "idle_workers",
                        "label": "Idle"
                    },
                    "applyCheckmkMetricColors": false
                }
            ]
        },
        {
            "id": 8,
            "type": "timeseries",
            "title": "MariaDB new connections",
            "gridPos": {
                "x": 12,
                "y": 12,
                "w": 12,
                "h": 8
            },
            "datasource": {
                "type": "checkmk-cloud-datasource",
                "uid": "checkmk"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "checkmk-cloud-datasource",
                        "uid": "checkmk"
                    },
                    "requestSpec": {
                        "graph_type": "single_metric",
                        "aggregation": "off",
                        "site": "cmk",
                        "host_name": "WordPress",
                        "service": "MySQL Sessions MariaDB",
                        "graph": "connect_rate",
                        "label": "Connections"
                    },
                    "applyCheckmkMetricColors": false
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "cps"
                },
                "overrides": []
            }
        },
        {
            "id": 9,
            "type": "timeseries",
            "title": "MariaDB sessions",
            "gridPos": {
                "x": 0,
                "y": 20,
                "w": 12,
                "h": 8
            },
            "datasource": {
                "type": "checkmk-cloud-datasource",
                "uid": "checkmk"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "checkmk-cloud-datasource",
                        "uid": "checkmk"
                    },
                    "requestSpec": {
                        "graph_type": "single_metric",
                        "aggregation": "off",
                        "site": "cmk",
                        "host_name": "WordPress",
                        "service": "MySQL Sessions MariaDB",
                        "graph": "total_sessions",
                        "label": "Total"
                    },
                    "applyCheckmkMetricColors": false
                },
                {
                    "refId": "B",
                    "datasource": {
                        "type": "checkmk-cloud-datasource",
                        "uid": "checkmk"
                    },
                    "requestSpec": {
                        "graph_type": "single_metric",
                        "aggregation": "off",
                        "site": "cmk",
                        "host_name": "WordPress",
                        "service": "MySQL Sessions MariaDB",
                        "graph": "running_sessions",
                        "label": "Running"
                    },
                    "applyCheckmkMetricColors": false
                }
            ]
        },
        {
            "id": 10,
            "type": "timeseries",
            "title": "Apache traffic",
            "gridPos": {
                "x": 12,
                "y": 20,
                "w": 12,
                "h": 8
            },
            "datasource": {
                "type": "checkmk-cloud-datasource",
                "uid": "checkmk"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "checkmk-cloud-datasource",
                        "uid": "checkmk"
                    },
                    "requestSpec": {
                        "graph_type": "single_metric",
                        "aggregation": "off",
                        "site": "cmk",
                        "host_name": "WordPress",
                        "service": "Apache wordpress:80 Status",
                        "graph": "data_transfer_rate",
                        "label": "Traffic"
                    },
                    "applyCheckmkMetricColors": false
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "Bps"
                },
                "overrides": []
            }
        }
    ]
}
EOF
    fi

}

configcheckmk() {

    mkdir -p config/checkmk/post-create

    if [[ ! -f config/checkmk/agent.py ]]; then
        cat << 'EOF' > config/checkmk/agent.py
#!/usr/bin/env python3
"""Prints the data of Apache and MariaDB as a Checkmk agent would, so that
neither needs one: agent.py <apache host> <mariadb host> <root's password>

Checkmk runs it every minute, for the rule that setup.py adds. A service that
does not answer is left out, and its checks report that."""

import sys
import urllib.request

import pymysql

apache, mariadb, password = sys.argv[1:]

print("<<<check_mk>>>")
print("AgentOS: linux")

try:
    with urllib.request.urlopen(f"http://{apache}/server-status?auto", timeout=10) as page:
        status = page.read().decode()
    print("<<<apache_status:sep(124)>>>")
    for line in status.splitlines():
        if line.strip():
            print(f"{apache}|80||{line}")
except OSError as error:
    print(f"Apache: {error}", file=sys.stderr)

try:
    with pymysql.connect(host=mariadb, user="root", password=password, connect_timeout=10) as connection:
        with connection.cursor() as cursor:
            cursor.execute("SHOW GLOBAL STATUS")
            rows = list(cursor.fetchall())
            cursor.execute("SHOW GLOBAL VARIABLES")
            rows += cursor.fetchall()
            cursor.execute(
                "SELECT table_schema, SUM(data_length + index_length), SUM(data_free)"
                " FROM information_schema.tables GROUP BY table_schema"
            )
            sizes = cursor.fetchall()
    print("<<<mysql_ping>>>\n[[MariaDB]]\nmysqld is alive")
    print("<<<mysql>>>\n[[MariaDB]]")
    for name, value in rows:
        print(f"{name}\t{value}")
    print("<<<mysql_capacity>>>\n[[MariaDB]]")
    for schema, size, free in sizes:
        print(f"{schema}\t{size or 0}\t{free or 0}")
except pymysql.Error as error:
    print("<<<mysql_ping>>>\n[[MariaDB]]")
    print(f"mysqladmin: connect to server failed: {error}")
EOF
    fi

    if [[ ! -f config/checkmk/setup.py ]]; then
        cat << 'EOF' > config/checkmk/setup.py
#!/usr/bin/env python3
"""Adds WordPress to Checkmk through its REST API: a host, rules for the site,
Apache and MariaDB, the services found and a user for Grafana. Does nothing if
Checkmk monitors the host already, and goes on where it stopped otherwise."""

import json
import os
import shlex
import sys
import time
import urllib.error
import urllib.request

API = os.environ["CHECKMK_API"]
PASSWORD = os.environ["LAB_PASSWORD"]
HOST = "WordPress"


def api(method, path, data=None, missing_ok=False):
    request = urllib.request.Request(
        API + path,
        method=method,
        data=None if data is None else json.dumps(data).encode(),
        headers={
            "Authorization": f"Bearer cmkadmin {PASSWORD}",
            "Accept": "application/json",
            "Content-Type": "application/json",
            "If-Match": "*",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            return json.loads(response.read() or "{}")
    except urllib.error.HTTPError as error:
        if missing_ok and error.code == 404:
            return None
        sys.exit(f"{method} {path}: {error.code} {error.read().decode()}")


def rule(ruleset, value):
    if api("GET", f"/domain-types/rule/collections/all?ruleset_name={ruleset}")["value"]:
        return
    api("POST", "/domain-types/rule/collections/all", {
        "ruleset": ruleset,
        "folder": "/",
        "properties": {"disabled": False},
        "value_raw": repr(value),
        "conditions": {"host_name": {"match_on": [HOST], "operator": "one_of"}},
    })


# known to the monitoring only after the last step
if api("GET", f"/objects/host/{HOST}", missing_ok=True):
    print(f"Checkmk already monitors {HOST}.")
    sys.exit()

# Grafana only reads; Checkmk takes no secret with fewer than 10 characters
if not api("GET", "/objects/user_config/grafana", missing_ok=True):
    api("POST", "/domain-types/user_config/collections/all", {
        "username": "grafana",
        "fullname": "Grafana",
        "roles": ["guest"],
        "auth_option": {"auth_type": "automation", "secret": f"{PASSWORD}-automation"},
    })

# agent.py, run by Checkmk itself, instead of an agent next to each service
rule("datasource_programs", shlex.join(["python3", "/lab/agent.py", "wordpress", "database", PASSWORD]))
rule("active_checks:httpv2", {
    "endpoints": [
        {"service_name": {"prefix": "none", "name": name}, "url": f"http://wordpress{path}"}
        for name, path in (("Home page", "/"), ("Login page", "/wp-login.php"))
    ],
    "standard_settings": {"server_response": {"expected": [200]}},
})

if not api("GET", f"/objects/host_config/{HOST}", missing_ok=True):
    api("POST", "/domain-types/host_config/collections/all", {
        "folder": "/",
        "host_name": HOST,
        "attributes": {"ipaddress": "wordpress"},
    })

# refresh runs the agent in the background and fix_all adds what it found
for attempt in range(30):
    for mode in ("refresh", "fix_all"):
        result = api("POST", "/domain-types/service_discovery_run/actions/start/invoke", {"host_name": HOST, "mode": mode})
    services = result["extensions"]["check_table"]
    if any(name.startswith("apache") for name in services) and any(name.startswith("mysql") for name in services):
        break
    time.sleep(2)
else:
    sys.exit("Checkmk found no services of Apache and MariaDB.")

api("POST", "/domain-types/activation_run/actions/activate-changes/invoke", {
    "redirect": False,
    "sites": ["cmk"],
    "force_foreign_changes": True,
})
print(f"Checkmk now monitors {HOST}.")
EOF
    fi

    if [[ ! -f config/checkmk/post-create/spread.sh ]]; then
        cat << 'EOF' > config/checkmk/post-create/spread.sh
#!/bin/bash

## Runs once Checkmk's site is created: the first checks are spread over one
## minute instead of five, to have something to look at sooner
sed -i 's/^max_service_check_spread=.*/max_service_check_spread=1/' /omd/sites/cmk/etc/nagios/nagios.d/tuning.cfg
EOF
        chmod +x config/checkmk/post-create/spread.sh
    fi

}

gitignore() {

    if [[ ! -f .gitignore ]]; then
        cat << EOF > .gitignore
## Docker related

/docker-compose.yml

## WordPress related

/wordpress
EOF
    fi

}

traffic() {

    ## requests WordPress pages for a few minutes, to have something to look at
    docker compose run --rm --no-deps --entrypoint /bin/sh wpcli -c ' \
        for i in $(seq 600); do \
            wget -q -O /dev/null http://wordpress/; \
            wget -q -O /dev/null "http://wordpress/?p=$((i % 20 + 1))"; \
            wget -q -O /dev/null "http://wordpress/?s=hello"; \
            sleep 0.2; \
        done'

}

start() {

    compose

    if [[ "$OSTYPE" == "linux-gnu"* ]]; then

        composehack

    fi

    gitignore
    configapache
    configgrafana
    configcheckmk

    mkdir -p wordpress

    ## waits until the database is ready and WordPress is copied
    docker compose up -d && \
    docker compose run --rm wpcli && \
    docker compose run --rm checkmk-setup && \
    echo "WordPress: $SITE_URL  Grafana: http://localhost:$GRAFANA_PORT  Checkmk: http://localhost:$CHECKMK_PORT  phpMyAdmin: http://localhost:$MYADMIN_PORT"

}

if ! declare -F "${1:-}" > /dev/null; then
    echo "Usage: $0 {start|clean|traffic}" >&2
    exit 1
fi

"$1" "${@:2}"
