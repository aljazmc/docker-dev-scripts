ARG PHP_VERSION=8.6.1

FROM php:$PHP_VERSION-apache-trixie

SHELL ["/bin/bash", "-euxo", "pipefail", "-c"]

ARG DEBIAN_FRONTEND=noninteractive \
    SNAPSHOT=20261212T000000Z

ENV APACHE_DOCUMENT_ROOT=/var/www/html/public

RUN <<'END'
## every Debian package as of this day, so a rebuild installs the same versions
sed -i -e "s|http://deb.debian.org/\(.*\)|http://snapshot.debian.org/archive/\1/$SNAPSHOT|" \
    -e '/^Suites:/a Check-Valid-Until: no' /etc/apt/sources.list.d/debian.sources
echo 'Acquire::Retries "10";' > /etc/apt/apt.conf.d/80-snapshot

apt-get update
apt-get install --no-install-recommends libonig-dev -y
apt-get dist-clean

## PHP images have no mbstring since 8.6
docker-php-ext-install mbstring mysqli pdo_mysql
a2enmod rewrite
sed -ri -e 's!/var/www/html!${APACHE_DOCUMENT_ROOT}!g' /etc/apache2/sites-available/*.conf
sed -ri -e 's!/var/www/!${APACHE_DOCUMENT_ROOT}!g' /etc/apache2/apache2.conf /etc/apache2/conf-available/*.conf
mv "$PHP_INI_DIR/php.ini-development" "$PHP_INI_DIR/php.ini"
END
