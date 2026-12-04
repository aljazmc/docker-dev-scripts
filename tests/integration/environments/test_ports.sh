#!/bin/bash
#
# For every environment that publishes ports, PORT_BASE moves all of them, in
# a row from PORT_BASE on, so two environments can run next to each other.
# docker-compose.yml keeps them for later calls, the default ports stay as
# they are, and a bad PORT_BASE or a second, different one is an error.
#
# Each runs on project.sh, linked into a temporary folder, with docker replaced
# by a stand-in, so no container, image or volume is touched.
#
# Run from anywhere: bash tests/integration/environments/test_ports.sh

repo=$(cd "$(dirname "$0")/../../.." && pwd) || exit 1
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
unset PORT_BASE

# the only call the steps may make is "docker compose version"
mkdir "$tmp/bin"
cat > "$tmp/bin/docker" << 'EOF'
#!/bin/sh
[ "$1 $2" = "compose version" ]
EOF
chmod +x "$tmp/bin/docker"
export PATH="$tmp/bin:$PATH"

failures=0
count=0

fail() {

    echo "FAIL: $name: $1" >&2
    failures=$((failures + 1))

}

# a new copy of the environment, in the current directory
fresh() {

    rm -rf "${tmp:?}/work"
    mkdir "$tmp/work"
    cd "$tmp/work" || exit 1
    ln -s "$script" project.sh

}

# the ports of docker-compose.yml on the host, sorted
published() {

    grep -oE '^ +- [0-9]+:[0-9]+$' docker-compose.yml | grep -oE '[0-9]+:' | tr -d : | sort -n | paste -sd' '

}

# the ports of the URLs that a text holds, sorted; 80 where a URL has none
urls() {

    grep -oE 'http://localhost(:[0-9]+)?' | sed -e 's|http://localhost$|80|' -e 's|.*:||' | sort -un | paste -sd' '

}

for script in "$repo"/*/project.sh; do
    grep -q "^ *ports:$" "$script" || continue
    count=$((count + 1))
    name=$(basename "$(dirname "$script")")

    fresh
    bash "$PWD/project.sh" compose || fail "compose fails"
    default=$(published)
    table=$(grep "^| .*http://localhost" "$(dirname "$script")/README.md" | urls)
    [ "$default" = "$table" ] || fail "publishes $default, the README says $table"
    number=$(wc -w <<< "$default")

    fresh
    PORT_BASE=9000 bash "$PWD/project.sh" compose || fail "compose with PORT_BASE fails"
    wanted=$(seq 9000 $((8999 + number)) | paste -sd' ')
    [ "$(published)" = "$wanted" ] || fail "PORT_BASE=9000 publishes $(published), expected $wanted"
    # what start prints, for the ports that docker-compose.yml keeps
    # (a script of its own, not bash -c, which has no BASH_SOURCE for kcov)
    sed "/^if ! declare -F/,\$d" project.sh > functions.sh
    {
        echo '. ./functions.sh; ports'
        grep -E '^ *echo "(Site|WordPress): ' project.sh
    } > print-ports.sh
    message=$(bash print-ports.sh | urls)
    [ "$message" = "$wanted" ] || fail "start prints the ports $message, expected $wanted"
    for url in $(grep -oE 'http://localhost[^ "]*' docker-compose.yml | urls); do
        [[ " $wanted " == *" $url "* ]] || fail "docker-compose.yml still has a URL with port $url"
    done

    # WordPress calls itself by its URL
    if grep -q "image: wordpress:" docker-compose.yml; then
        grep -q "content: Listen 9000" docker-compose.yml || fail "Apache does not listen on port 9000"
    fi

    PORT_BASE=9000 bash "$PWD/project.sh" compose || fail "the same PORT_BASE again fails"
    PORT_BASE=9100 bash "$PWD/project.sh" compose 2> /dev/null && fail "another PORT_BASE exits with 0"
    [ "$(published)" = "$wanted" ] || fail "another PORT_BASE changes docker-compose.yml"

    for bad in 0 80 abc 1e4 09000 -1 65535 70000 99999 "9000 "; do
        fresh
        PORT_BASE=$bad bash "$PWD/project.sh" compose > /dev/null 2> err.log && fail "PORT_BASE='$bad' exits with 0"
        [ -s err.log ] || fail "PORT_BASE='$bad' prints nothing on stderr"
        [ ! -e docker-compose.yml ] || fail "PORT_BASE='$bad' writes docker-compose.yml"
    done
done

[ "$count" -gt 0 ] || { echo "FAIL: no environment publishes ports" >&2; exit 1; }
if [ "$failures" -gt 0 ]; then
    echo "FAILED: $failures checks in $count environments" >&2
    exit 1
fi
echo "PASS: $count environments"
