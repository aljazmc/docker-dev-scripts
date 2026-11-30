FROM debian:13.8

SHELL ["/bin/bash", "-euxo", "pipefail", "-c"]

ARG DEBIAN_FRONTEND=noninteractive \
    SNAPSHOT=20261130T000000Z \
    USER=django

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    VIRTUAL_ENV="/home/$USER/.venv" \
    PATH="/home/$USER/.venv/bin:$PATH"

RUN <<'END'
runtimeDeps=(
    ca-certificates
    sudo
)
libraries=(
    python3
    python3-venv
)
## every Debian package as of this day, so a rebuild installs the same versions
sed -i -e "s|http://deb.debian.org/\(.*\)|http://snapshot.debian.org/archive/\1/$SNAPSHOT|" \
    -e '/^Suites:/a Check-Valid-Until: no' /etc/apt/sources.list.d/debian.sources
echo 'Acquire::Retries "10";' > /etc/apt/apt.conf.d/80-snapshot

apt-get update
apt-get install --no-install-recommends ${runtimeDeps[@]} ${libraries[@]} -y
apt-get dist-clean

groupadd --gid 1000 $USER
useradd --uid 1000 --gid $USER --shell /bin/bash --create-home $USER
echo "$USER:$USER" | chpasswd
echo "${USER} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/90-$USER
END

USER $USER
WORKDIR /home/$USER

CMD [ "bash" ]
