#!/bin/bash
#
# For every environment, "./project.sh clean" removes nothing unless it is
# confirmed with yes or called with --force, and nothing at all from another
# directory. Each runs on project.sh, linked into a temporary folder, with
# docker replaced by a stand-in, so no container, image or volume is touched.
#
# Run from anywhere: bash tests/integration/environments/test_clean.sh

repo=$(cd "$(dirname "$0")/../../.." && pwd) || exit 1
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT

# writes each call to calls.log, apart from "docker compose version"
mkdir "$tmp/bin"
cat > "$tmp/bin/docker" << 'EOF'
#!/bin/sh
[ "$1 $2" = "compose version" ] || echo "docker $*" >> "$CALLS"
[ -z "$DOWN_FAILS" ]
EOF
chmod +x "$tmp/bin/docker"
export CALLS="$tmp/calls.log" PATH="$tmp/bin:$PATH"

failures=0
count=0

fail() {

    echo "FAIL: $name: $1" >&2
    failures=$((failures + 1))

}

# files of your own in the current directory, and no docker calls yet
work() {

    mkdir -p src
    touch src/main.c docker-compose.yml
    : > "$CALLS"

}

kept() {

    [ -e src/main.c ] || fail "$1 removed files"
    [ ! -s "$CALLS" ] || fail "$1 called docker"

}

removed() {

    [ ! -e src ] || fail "$1 left files"
    if [ ! -e project.sh ] || [ ! -e Dockerfile ] || [ ! -e README.md ]; then
        fail "$1 removed files of the environment"
    fi
    grep -q "^docker compose .*down -v" "$CALLS" || fail "$1 did not call docker compose down"

}

for script in "$repo"/*/project.sh; do
    count=$((count + 1))
    name=$(basename "$(dirname "$script")")
    mkdir "$tmp/$name"
    cd "$tmp/$name" || exit 1
    ln -s "$script" project.sh
    touch Dockerfile README.md

    work
    bash "$PWD/project.sh" clean < /dev/null > "$tmp/out.log" 2>&1 && fail "clean without a terminal exits with 0"
    kept "clean without a terminal"
    grep -qx "./src" "$tmp/out.log" || fail "clean does not list the files"

    (cd "$tmp" && bash "$tmp/$name/project.sh" clean --force) > /dev/null 2>&1
    kept "clean --force from another directory"
    [ -e "$tmp/bin/docker" ] || { fail "clean --force from another directory removed its files"; break; }

    # with a terminal, if script of util-linux can make one
    if script -qec true /dev/null < /dev/null > /dev/null 2>&1; then
        echo y | script -qec "bash '$PWD/project.sh' clean" /dev/null > /dev/null 2>&1
        kept "clean answered with y"
        echo yes | script -qec "bash '$PWD/project.sh' clean" /dev/null > /dev/null 2>&1
        removed "clean answered with yes"
    fi

    work
    bash "$PWD/project.sh" clean --force > /dev/null 2>&1 < /dev/null
    removed "clean --force"

    work
    rm docker-compose.yml
    bash "$PWD/project.sh" clean --force > /dev/null 2>&1 < /dev/null || fail "clean --force without docker-compose.yml fails"
    [ ! -e src ] || fail "clean --force without docker-compose.yml left files"
    [ ! -s "$CALLS" ] || fail "clean --force without docker-compose.yml called docker"

    work
    DOWN_FAILS=1 bash "$PWD/project.sh" clean --force > /dev/null 2>&1 < /dev/null && fail "clean --force exits with 0 though docker failed"
    [ -e src/main.c ] || fail "clean --force removed files though docker failed"
done

if [ "$failures" -gt 0 ]; then
    echo "FAILED: $failures checks in $count environments" >&2
    exit 1
fi
echo "PASS: $count environments"
