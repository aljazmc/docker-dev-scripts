#!/bin/bash
#
# On a machine without /dev/dri and /dev/snd, such as a CI container, the
# environments that pass the GPU and the sound through write no empty
# "devices:" key: an empty one is null, which docker compose 5.8 rejects. With
# them, the list holds /dev/dri. ls is stood in for, to hide the two devices.
#
# Run from anywhere: bash tests/unit/compose/test_writes_no_empty_devices_list.sh

repo=$(cd "$(dirname "$0")/../../.." && pwd) || exit 1
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT

mkdir "$tmp/bin" "$tmp/hidden"
# shellcheck disable=SC2016 # the stand-ins expand them
printf '#!/bin/sh\n[ "$1 $2" = "compose version" ]\n' > "$tmp/bin/docker"
real_ls=$(command -v ls)
# shellcheck disable=SC2016 # the stand-ins expand them
{
    echo '#!/bin/sh'
    echo 'for argument; do'
    echo '    case $argument in /dev/dri|/dev/snd) exit 2 ;; esac'
    echo 'done'
    echo "exec \"$real_ls\" \"\$@\""
} > "$tmp/hidden/ls"
chmod +x "$tmp/bin/docker" "$tmp/hidden/ls"

failures=0
count=0
for script in "$repo"/*/project.sh; do
    grep -q '/dev/dri:/dev/dri' "$script" || continue
    count=$((count + 1))
    name=$(basename "$(dirname "$script")")

    for machine in without with; do
        work="$tmp/$machine-$name"
        mkdir "$work"
        ln -s "$script" "$work/project.sh"
        path="$tmp/bin:$PATH"
        [ "$machine" = without ] && path="$tmp/hidden:$path"
        (cd "$work" && PATH="$path" bash "$work/project.sh" compose) > /dev/null 2>&1
        # the devices key of the service, at eight spaces, and the line after it
        devices=$(grep -A1 '^        devices:$' "$work/docker-compose.yml")

        if [ -n "$devices" ] && [[ "$(sed -n 2p <<< "$devices")" != "            - "* ]]; then
            echo "FAIL: $name: an empty devices key on a machine $machine devices" >&2
            failures=$((failures + 1))
        elif [ "$machine" = with ] && [ -e /dev/dri ] && [[ "$devices" != *"- /dev/dri:/dev/dri"* ]]; then
            echo "FAIL: $name: no /dev/dri in the devices list" >&2
            failures=$((failures + 1))
        fi
    done
done

if [ "$count" -eq 0 ]; then
    echo "FAIL: no environment passes devices through" >&2
    exit 1
fi
if [ "$failures" -gt 0 ]; then
    echo "FAILED: $failures" >&2
    exit 1
fi
echo "PASS: $count environments"
