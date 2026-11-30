FROM drupal:11.4.14-php8.5-apache-trixie

SHELL ["/bin/bash", "-euxo", "pipefail", "-c"]

ARG DEBIAN_FRONTEND=noninteractive \
    SNAPSHOT=20261130T000000Z

RUN <<'END'
## drush uses the mysql client for site:install and the sql:* commands
## every Debian package as of this day, so a rebuild installs the same versions
sed -i -e "s|http://deb.debian.org/\(.*\)|http://snapshot.debian.org/archive/\1/$SNAPSHOT|" \
    -e '/^Suites:/a Check-Valid-Until: no' /etc/apt/sources.list.d/debian.sources
echo 'Acquire::Retries "10";' > /etc/apt/apt.conf.d/80-snapshot

apt-get update
apt-get install --no-install-recommends mariadb-client -y
apt-get dist-clean

## development settings: show errors and pick up code changes immediately
mv "$PHP_INI_DIR/php.ini-development" "$PHP_INI_DIR/php.ini"
echo 'opcache.revalidate_freq=0' > "$PHP_INI_DIR/conf.d/zz-development.ini"
END
