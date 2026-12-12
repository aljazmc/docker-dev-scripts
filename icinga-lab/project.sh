#!/bin/bash

set -euo pipefail

## Variables

PROJECT_NAME=$(basename "$PWD") ## PROJECT_NAME = parent directory
PROJECT_UID=$(id -u)
PROJECT_GID=$(id -g)
PROJECT_GROUPS=$({ id -G; stat -c %g /dev/dri/* /dev/kvm /dev/snd/* || true; } 2>/dev/null | tr ' ' '\n' | sort -un \
    | sed "/^0\?$/d; /^$PROJECT_GID$/d" | sed 's/.*/\\n\\1    - "&"/' | tr -d '\n') ## your groups and those of the GPU, KVM and sound devices, as group_add lines for composehack
ICINGA_VERSION=2.16.7
ICINGADB_VERSION=1.6.0
ICINGAWEB_VERSION=2.14.1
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
        ICINGA_PORT=8081
    elif [[ $PORT_BASE =~ ^[1-9][0-9]{3,4}$ ]] && ((PORT_BASE >= 1024 && PORT_BASE <= 65532)); then
        SITE_PORT=$PORT_BASE
        MYADMIN_PORT=$((PORT_BASE + 1))
        GRAFANA_PORT=$((PORT_BASE + 2))
        ICINGA_PORT=$((PORT_BASE + 3))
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
        ports:
            - $GRAFANA_PORT:3000
        depends_on:
            - influxdb

    icinga:
        image: icinga/icinga2:$ICINGA_VERSION
        ## the certificates of the API are made for this name
        hostname: icinga
        command: [ icinga2, daemon, -c, /icinga/icinga2.conf ]
        volumes:
            - icinga_data:/data
            - ./config/icinga:/icinga:ro
        environment:
            ICINGA_MASTER:          1
            LAB_PASSWORD:           $PROJECT_NAME
            LAB_GRAFANA_URL:        http://localhost:$GRAFANA_PORT
        healthcheck:
            test: [ CMD, bash, -c, "echo > /dev/tcp/127.0.0.1/5665" ]
            interval: 5s
            timeout: 5s
            retries: 30
        depends_on:
            icinga-redis:
                condition: service_healthy
            influxdb:
                condition: service_healthy

    icinga-db:
        image: mariadb:11.8.10
        volumes:
            - icinga_db_data:/var/lib/mysql
            - ./config/icinga-db:/docker-entrypoint-initdb.d:ro
        environment:
            MARIADB_ROOT_PASSWORD:  $PROJECT_NAME
            MARIADB_DATABASE:       icingadb
            MARIADB_USER:           icinga
            MARIADB_PASSWORD:       $PROJECT_NAME
        healthcheck:
            test: [ CMD, healthcheck.sh, --connect, --innodb_initialized ]
            interval: 5s
            timeout: 5s
            retries: 30

    icinga-redis:
        image: redis:8.8.6-alpine
        healthcheck:
            test: [ CMD, redis-cli, ping ]
            interval: 5s
            timeout: 5s
            retries: 30

    icinga-web:
        image: icinga/icingaweb2:$ICINGAWEB_VERSION
        volumes:
            - icinga_web_data:/data
        environment:
            icingaweb.enabledModules: icingadb
            icingaweb.passwords.icingaweb2.$PROJECT_NAME: $PROJECT_NAME
            icingaweb.authentication.icingaweb2.backend: db
            icingaweb.authentication.icingaweb2.resource: icingaweb_db
            icingaweb.config.global.config_resource: icingaweb_db
            icingaweb.config.logging.log: php
            icingaweb.groups.icingaweb2.backend: db
            icingaweb.groups.icingaweb2.resource: icingaweb_db
            icingaweb.modules.icingadb.config.icingadb.resource: icingadb
            icingaweb.modules.icingadb.redis.redis1.host: icinga-redis
            icingaweb.modules.icingadb.redis.redis1.port: 6379
            icingaweb.modules.icingadb.commandtransports.icinga2.transport: api
            icingaweb.modules.icingadb.commandtransports.icinga2.host: icinga
            icingaweb.modules.icingadb.commandtransports.icinga2.port: 5665
            icingaweb.modules.icingadb.commandtransports.icinga2.username: icingaweb
            icingaweb.modules.icingadb.commandtransports.icinga2.password: $PROJECT_NAME
            icingaweb.resources.icingaweb_db.type: db
            icingaweb.resources.icingaweb_db.db: mysql
            icingaweb.resources.icingaweb_db.host: icinga-db
            icingaweb.resources.icingaweb_db.dbname: icingaweb
            icingaweb.resources.icingaweb_db.username: icinga
            icingaweb.resources.icingaweb_db.password: $PROJECT_NAME
            icingaweb.resources.icingaweb_db.charset: utf8mb4
            icingaweb.resources.icingadb.type: db
            icingaweb.resources.icingadb.db: mysql
            icingaweb.resources.icingadb.host: icinga-db
            icingaweb.resources.icingadb.dbname: icingadb
            icingaweb.resources.icingadb.username: icinga
            icingaweb.resources.icingadb.password: $PROJECT_NAME
            icingaweb.resources.icingadb.charset: utf8mb4
            icingaweb.roles.Administrators.users: $PROJECT_NAME
            icingaweb.roles.Administrators.permissions: "*"
        ports:
            - $ICINGA_PORT:8080
        depends_on:
            icinga:
                condition: service_healthy
            icinga-db:
                condition: service_healthy

    icingadb:
        image: icinga/icingadb:$ICINGADB_VERSION
        restart: on-failure
        environment:
            ICINGADB_REDIS_HOST:    icinga-redis
            ICINGADB_REDIS_PORT:    6379
            ICINGADB_DATABASE_HOST: icinga-db
            ICINGADB_DATABASE_DATABASE: icingadb
            ICINGADB_DATABASE_USER: icinga
            ICINGADB_DATABASE_PASSWORD: $PROJECT_NAME
        depends_on:
            icinga-db:
                condition: service_healthy
            icinga-redis:
                condition: service_healthy

    influxdb:
        image: influxdb:2.10.3-alpine
        volumes:
            - influxdb_data:/var/lib/influxdb2
        environment:
            DOCKER_INFLUXDB_INIT_MODE: setup
            DOCKER_INFLUXDB_INIT_USERNAME: $PROJECT_NAME
            ## InfluxDB takes no password with fewer than 8 characters
            DOCKER_INFLUXDB_INIT_PASSWORD: $PROJECT_NAME-influxdb
            DOCKER_INFLUXDB_INIT_ORG: icinga
            DOCKER_INFLUXDB_INIT_BUCKET: icinga
            DOCKER_INFLUXDB_INIT_ADMIN_TOKEN: $PROJECT_NAME
        healthcheck:
            test: [ CMD, influx, ping ]
            interval: 5s
            timeout: 5s
            retries: 30

    myadmin:
        image: phpmyadmin/phpmyadmin:5.2.3
        environment:
            PMA_HOSTS:              database,icinga-db
            PMA_PORT:               3306
            MYSQL_ROOT_PASSWORD:    $PROJECT_NAME
        ports:
            - $MYADMIN_PORT:80
        depends_on:
            - database
            - icinga-db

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
    db_data:
    grafana_data:
    icinga_data:
    icinga_db_data:
    icinga_web_data:
    influxdb_data:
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
    - name: InfluxDB
      type: influxdb
      uid: influxdb
      access: proxy
      url: http://influxdb:8086
      isDefault: true
      jsonData:
          version: InfluxQL
          dbName: icinga
          httpMode: POST
          httpHeaderName1: Authorization
      secureJsonData:
          httpHeaderValue1: Token $PROJECT_NAME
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
            "title": "WordPress up",
            "gridPos": {
                "x": 0,
                "y": 0,
                "w": 6,
                "h": 4
            },
            "datasource": {
                "type": "influxdb",
                "uid": "influxdb"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "influxdb",
                        "uid": "influxdb"
                    },
                    "rawQuery": true,
                    "resultFormat": "time_series",
                    "query": "SELECT last(\"state\") FROM \"http\" WHERE \"hostname\" = 'WordPress' AND \"service\" = 'Home page' AND $timeFilter"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "mappings": [
                        {
                            "type": "value",
                            "options": {
                                "0": {
                                    "text": "UP",
                                    "color": "green"
                                },
                                "1": {
                                    "text": "WARNING",
                                    "color": "orange"
                                },
                                "2": {
                                    "text": "DOWN",
                                    "color": "red"
                                },
                                "3": {
                                    "text": "UNKNOWN",
                                    "color": "purple"
                                }
                            }
                        }
                    ]
                },
                "overrides": []
            }
        },
        {
            "id": 2,
            "type": "stat",
            "title": "Login page up",
            "gridPos": {
                "x": 6,
                "y": 0,
                "w": 6,
                "h": 4
            },
            "datasource": {
                "type": "influxdb",
                "uid": "influxdb"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "influxdb",
                        "uid": "influxdb"
                    },
                    "rawQuery": true,
                    "resultFormat": "time_series",
                    "query": "SELECT last(\"state\") FROM \"http\" WHERE \"hostname\" = 'WordPress' AND \"service\" = 'Login page' AND $timeFilter"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "mappings": [
                        {
                            "type": "value",
                            "options": {
                                "0": {
                                    "text": "UP",
                                    "color": "green"
                                },
                                "1": {
                                    "text": "WARNING",
                                    "color": "orange"
                                },
                                "2": {
                                    "text": "DOWN",
                                    "color": "red"
                                },
                                "3": {
                                    "text": "UNKNOWN",
                                    "color": "purple"
                                }
                            }
                        }
                    ]
                },
                "overrides": []
            }
        },
        {
            "id": 3,
            "type": "stat",
            "title": "Apache up",
            "gridPos": {
                "x": 12,
                "y": 0,
                "w": 6,
                "h": 4
            },
            "datasource": {
                "type": "influxdb",
                "uid": "influxdb"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "influxdb",
                        "uid": "influxdb"
                    },
                    "rawQuery": true,
                    "resultFormat": "time_series",
                    "query": "SELECT last(\"state\") FROM \"apache_status\" WHERE \"hostname\" = 'WordPress' AND \"service\" = 'Apache' AND $timeFilter"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "mappings": [
                        {
                            "type": "value",
                            "options": {
                                "0": {
                                    "text": "UP",
                                    "color": "green"
                                },
                                "1": {
                                    "text": "WARNING",
                                    "color": "orange"
                                },
                                "2": {
                                    "text": "DOWN",
                                    "color": "red"
                                },
                                "3": {
                                    "text": "UNKNOWN",
                                    "color": "purple"
                                }
                            }
                        }
                    ]
                },
                "overrides": []
            }
        },
        {
            "id": 4,
            "type": "stat",
            "title": "MariaDB up",
            "gridPos": {
                "x": 18,
                "y": 0,
                "w": 6,
                "h": 4
            },
            "datasource": {
                "type": "influxdb",
                "uid": "influxdb"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "influxdb",
                        "uid": "influxdb"
                    },
                    "rawQuery": true,
                    "resultFormat": "time_series",
                    "query": "SELECT last(\"state\") FROM \"mysql\" WHERE \"hostname\" = 'WordPress' AND \"service\" = 'MariaDB' AND $timeFilter"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "mappings": [
                        {
                            "type": "value",
                            "options": {
                                "0": {
                                    "text": "UP",
                                    "color": "green"
                                },
                                "1": {
                                    "text": "WARNING",
                                    "color": "orange"
                                },
                                "2": {
                                    "text": "DOWN",
                                    "color": "red"
                                },
                                "3": {
                                    "text": "UNKNOWN",
                                    "color": "purple"
                                }
                            }
                        }
                    ]
                },
                "overrides": []
            }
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
                "type": "influxdb",
                "uid": "influxdb"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "influxdb",
                        "uid": "influxdb"
                    },
                    "rawQuery": true,
                    "resultFormat": "time_series",
                    "query": "SELECT mean(\"value\") FROM \"http\" WHERE \"hostname\" = 'WordPress' AND \"service\" = 'Home page' AND \"metric\" = 'time' AND $timeFilter GROUP BY time($__interval) fill(none)",
                    "alias": "Home page"
                },
                {
                    "refId": "B",
                    "datasource": {
                        "type": "influxdb",
                        "uid": "influxdb"
                    },
                    "rawQuery": true,
                    "resultFormat": "time_series",
                    "query": "SELECT mean(\"value\") FROM \"http\" WHERE \"hostname\" = 'WordPress' AND \"service\" = 'Login page' AND \"metric\" = 'time' AND $timeFilter GROUP BY time($__interval) fill(none)",
                    "alias": "Login page"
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
                "type": "influxdb",
                "uid": "influxdb"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "influxdb",
                        "uid": "influxdb"
                    },
                    "rawQuery": true,
                    "resultFormat": "time_series",
                    "query": "SELECT non_negative_derivative(last(\"value\"), 1s) FROM \"apache_status\" WHERE \"hostname\" = 'WordPress' AND \"service\" = 'Apache' AND \"metric\" = 'requests' AND $timeFilter GROUP BY time($__interval) fill(none)",
                    "alias": "Requests"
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
                "type": "influxdb",
                "uid": "influxdb"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "influxdb",
                        "uid": "influxdb"
                    },
                    "rawQuery": true,
                    "resultFormat": "time_series",
                    "query": "SELECT mean(\"value\") FROM \"apache_status\" WHERE \"hostname\" = 'WordPress' AND \"service\" = 'Apache' AND \"metric\" = 'busy_workers' AND $timeFilter GROUP BY time($__interval) fill(none)",
                    "alias": "Busy"
                },
                {
                    "refId": "B",
                    "datasource": {
                        "type": "influxdb",
                        "uid": "influxdb"
                    },
                    "rawQuery": true,
                    "resultFormat": "time_series",
                    "query": "SELECT mean(\"value\") FROM \"apache_status\" WHERE \"hostname\" = 'WordPress' AND \"service\" = 'Apache' AND \"metric\" = 'idle_workers' AND $timeFilter GROUP BY time($__interval) fill(none)",
                    "alias": "Idle"
                }
            ]
        },
        {
            "id": 8,
            "type": "timeseries",
            "title": "MariaDB queries",
            "gridPos": {
                "x": 12,
                "y": 12,
                "w": 12,
                "h": 8
            },
            "datasource": {
                "type": "influxdb",
                "uid": "influxdb"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "influxdb",
                        "uid": "influxdb"
                    },
                    "rawQuery": true,
                    "resultFormat": "time_series",
                    "query": "SELECT non_negative_derivative(last(\"value\"), 1s) FROM \"mysql\" WHERE \"hostname\" = 'WordPress' AND \"service\" = 'MariaDB' AND \"metric\" = 'Questions' AND $timeFilter GROUP BY time($__interval) fill(none)",
                    "alias": "Queries"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "qps"
                },
                "overrides": []
            }
        },
        {
            "id": 9,
            "type": "timeseries",
            "title": "MariaDB connections",
            "gridPos": {
                "x": 0,
                "y": 20,
                "w": 12,
                "h": 8
            },
            "datasource": {
                "type": "influxdb",
                "uid": "influxdb"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "influxdb",
                        "uid": "influxdb"
                    },
                    "rawQuery": true,
                    "resultFormat": "time_series",
                    "query": "SELECT mean(\"value\") FROM \"mysql\" WHERE \"hostname\" = 'WordPress' AND \"service\" = 'MariaDB' AND \"metric\" = 'Threads_connected' AND $timeFilter GROUP BY time($__interval) fill(none)",
                    "alias": "Connections"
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
                "type": "influxdb",
                "uid": "influxdb"
            },
            "targets": [
                {
                    "refId": "A",
                    "datasource": {
                        "type": "influxdb",
                        "uid": "influxdb"
                    },
                    "rawQuery": true,
                    "resultFormat": "time_series",
                    "query": "SELECT non_negative_derivative(last(\"value\"), 1s) FROM \"apache_status\" WHERE \"hostname\" = 'WordPress' AND \"service\" = 'Apache' AND \"metric\" = 'traffic' AND $timeFilter GROUP BY time($__interval) fill(none)",
                    "alias": "Traffic"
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

configicinga() {

    mkdir -p config/icinga config/icinga-db

    if [[ ! -f config/icinga-db/icingaweb.sql ]]; then
        cat << 'EOF' > config/icinga-db/icingaweb.sql
-- Icinga DB uses the database icingadb, Icinga Web one of its own
CREATE DATABASE icingaweb;
GRANT ALL ON icingaweb.* TO 'icinga'@'%';
EOF
    fi

    if [[ ! -f config/icinga/check_apache_status ]]; then
        cat << 'EOF' > config/icinga/check_apache_status
#!/bin/bash

## Check plugin for Apache's server-status page: check_apache_status <url>

if ! status=$(curl -fsS --max-time 10 "$1?auto" 2>&1); then
    echo "APACHE CRITICAL - $status"
    exit 2
fi

awk -F ': ' '
    { value[$1] = $2 }
    END {
        if (!("BusyWorkers" in value)) {
            print "APACHE UNKNOWN - no server-status page"
            exit 3
        }
        printf "APACHE OK - %d busy and %d idle workers", value["BusyWorkers"], value["IdleWorkers"]
        printf "|requests=%dc traffic=%.0fB", value["Total Accesses"], value["Total kBytes"] * 1024
        printf " busy_workers=%d idle_workers=%d\n", value["BusyWorkers"], value["IdleWorkers"]
    }' <<< "$status"
EOF
        chmod +x config/icinga/check_apache_status
    fi

    if [[ ! -f config/icinga/icinga2.conf ]]; then
        cat << 'EOF' > config/icinga/icinga2.conf
/*
 * Icinga 2 and what it monitors, in place of /etc/icinga2/icinga2.conf.
 * After changing it: docker compose restart icinga
 */

include "/etc/icinga2/constants.conf"
include "/etc/icinga2/zones.conf"
include <itl>
include <plugins>

/* Features */

object CheckerComponent "checker" { }

object ApiListener "api" { }

object IcingaDB "icingadb" {
    host = "icinga-redis"
    port = 6379
}

/* the performance data, for Grafana */
object Influxdb2Writer "influxdb2" {
    host = "influxdb"
    port = 8086
    organization = "icinga"
    bucket = "icinga"
    auth_token = getenv("LAB_PASSWORD")
    flush_interval = 5s
    enable_send_metadata = true
    host_template = {
        measurement = "$host.check_command$"
        tags = {
            hostname = "$host.name$"
        }
    }
    service_template = {
        measurement = "$service.check_command$"
        tags = {
            hostname = "$host.name$"
            service = "$service.name$"
        }
    }
}

/* Icinga Web sends its commands, e.g. "Check now", as this user */
object ApiUser "icingaweb" {
    password = getenv("LAB_PASSWORD")
    permissions = [ "status/query", "actions/*", "objects/query/*", "objects/modify/*" ]
}

/* Checks */

object CheckCommand "apache_status" {
    command = [ "/icinga/check_apache_status", "$apache_status_url$" ]
}

template Service "lab" {
    check_interval = 30s
    retry_interval = 10s
    max_check_attempts = 3
    action_url = getenv("LAB_GRAFANA_URL")
}

object Host "WordPress" {
    address = "wordpress"
    check_command = "tcp"
    vars.tcp_port = 80
    check_interval = 30s
    retry_interval = 10s
    max_check_attempts = 3
    action_url = getenv("LAB_GRAFANA_URL")
}

object Service "Home page" {
    import "lab"
    host_name = "WordPress"
    check_command = "http"
    vars.http_uri = "/"
    vars.http_expect = "200"
}

object Service "Login page" {
    import "lab"
    host_name = "WordPress"
    check_command = "http"
    vars.http_uri = "/wp-login.php"
    vars.http_expect = "200"
}

object Service "Apache" {
    import "lab"
    host_name = "WordPress"
    check_command = "apache_status"
    vars.apache_status_url = "http://wordpress/server-status"
}

object Service "MariaDB" {
    import "lab"
    host_name = "WordPress"
    check_command = "mysql"
    vars.mysql_hostname = "database"
    vars.mysql_username = "root"
    vars.mysql_password = getenv("LAB_PASSWORD")
}
EOF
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
    configicinga

    mkdir -p wordpress

    ## waits until the database is ready and WordPress is copied
    docker compose up -d && \
    docker compose run --rm wpcli && \
    echo "WordPress: $SITE_URL  Grafana: http://localhost:$GRAFANA_PORT  Icinga: http://localhost:$ICINGA_PORT  phpMyAdmin: http://localhost:$MYADMIN_PORT"

}

if ! declare -F "${1:-}" > /dev/null; then
    echo "Usage: $0 {start|clean|traffic}" >&2
    exit 1
fi

"$1" "${@:2}"
