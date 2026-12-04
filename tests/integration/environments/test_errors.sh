#!/bin/bash
#
# For every environment, project.sh fails loudly: with an exit code other than
# 0 and a message on stderr. That goes for a call without a function or with
# an unknown one, a system it does not run on, a missing Compose plugin or
# terminal, and each docker call of "./project.sh start", which are made to
# fail one after the other. If none fails, start exits with 0.
#
# Each runs on project.sh, linked into a temporary folder, with docker and the
# other programs it needs replaced by stand-ins, so no container, image or
# volume is touched.
#
# Run from anywhere: bash tests/integration/environments/test_errors.sh

repo=$(cd "$(dirname "$0")/../../.." && pwd) || exit 1
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
export CALLS="$tmp/calls.log"

# counts its calls and fails at call number $FAIL_AT, or if it has no plugin
# ($NO_PLUGIN); otherwise makes the files that start needs from the real one
mkdir "$tmp/bin"
cat > "$tmp/bin/docker" << 'EOF'
#!/bin/bash
[ -z "${NO_PLUGIN:-}" ] || { echo "docker: no compose plugin" >&2; exit 1; }
[ "$1 $2" = "compose version" ] && exit 0
echo "docker ${*//$'\n'/ }" >> "$CALLS"
if [ "$(wc -l < "$CALLS")" -eq "${FAIL_AT:-0}" ]; then
    echo "docker: made to fail" >&2
    exit 1
fi
case "$*" in
    *"create-project"*drupal*) mkdir drupal ;;
    *"create-project"*laravel*) mkdir laravel && touch laravel/{artisan,.env.example} ;;
    *"startproject config"*) mkdir config ;;
    *"gradle init"*) mkdir -p app/app/src/{main,test}/kotlin/org/example app/gradle ;;
    *"wp-coding-standards/wpcs"*) mkdir -p vendor/wp-coding-standards/wpcs && touch vendor/wp-coding-standards/wpcs/phpcs.xml.dist.sample ;;
    *"drush status"*) echo "Successful" ;;
    "compose up -d") touch configuration.php ;;
esac
exit 0
EOF
for program in mate-terminal sleep; do
    printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/$program"
done
chmod +x "$tmp"/bin/*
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
    touch Dockerfile README.md
    : > "$CALLS"

}

# loud <description> <command...>: it fails, with a message on stderr
loud() {

    local description=$1
    shift
    if "$@" > /dev/null 2> "$tmp/err.log" < /dev/null; then
        fail "$description exits with 0"
    elif [ ! -s "$tmp/err.log" ]; then
        fail "$description fails without a message on stderr"
    elif grep -q "unbound variable" "$tmp/err.log"; then
        fail "$description: $(cat "$tmp/err.log")"
    fi

}

for script in "$repo"/*/project.sh; do
    count=$((count + 1))
    name=$(basename "$(dirname "$script")")

    fresh
    loud "no function" bash "$PWD/project.sh"
    grep -q "^Usage:.*start|clean" "$tmp/err.log" || fail "no function does not print the usage"
    loud "an unknown function" bash "$PWD/project.sh" no-such-function

    if grep -q "OSTYPE\" != \"linux-gnu" project.sh; then
        loud "another system" env OSTYPE=darwin23 bash "$PWD/project.sh" start
        [ ! -s "$CALLS" ] || fail "another system still calls docker"
    fi

    loud "start without the Compose plugin" env NO_PLUGIN=1 bash "$PWD/project.sh" start

    if grep -q "command -v mate-terminal" project.sh; then
        fresh
        mv "$tmp/bin/mate-terminal" "$tmp/mate-terminal"
        # only a PATH without a real one shows
        command -v mate-terminal > /dev/null || loud "start without mate-terminal" bash "$PWD/project.sh" start
        mv "$tmp/mate-terminal" "$tmp/bin/mate-terminal"
    fi

    if grep -q "^makebundles()" project.sh; then
        fresh
        loud "makebundles without bundles" bash "$PWD/project.sh" makebundles
    fi

    fresh
    if ! bash "$PWD/project.sh" start > "$tmp/out.log" 2>&1 < /dev/null; then
        fail "start exits with an error though nothing failed"
        tail -n 5 "$tmp/out.log" >&2
    fi
    calls=$(wc -l < "$CALLS")
    [ "$calls" -gt 0 ] || fail "start does not call docker"

    for ((call = 1; call <= calls; call++)); do
        fresh
        loud "start with docker call $call of $calls failing" env FAIL_AT="$call" bash "$PWD/project.sh" start
        [ "$(wc -l < "$CALLS")" -eq "$call" ] || fail "start goes on after docker call $call of $calls failed"
    done
done

if [ "$failures" -gt 0 ]; then
    echo "FAILED: $failures checks in $count environments" >&2
    exit 1
fi
echo "PASS: $count environments"
