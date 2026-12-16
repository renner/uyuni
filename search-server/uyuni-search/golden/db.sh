#!/bin/bash
# SPDX-FileCopyrightText: 2026 SUSE LLC
#
# SPDX-License-Identifier: GPL-2.0-only
#
# The PostgreSQL of the comparison and the tests of uyuni-search, in a container that survives reboots.
#
#   db.sh init     create it, once: runs the init script of the image (schema of this checkout, about 3 minutes)
#   db.sh start    start it, creating the container if it does not exist yet. Waits until it accepts connections
#   db.sh stop     stop PostgreSQL cleanly (fast shutdown), then the container
#   db.sh copies   (re)create susemanager_old (for the old server) and susemanager_test (for the unit tests of the
#                  project, which empty their tables) as copies of susemanager. Stop both servers first
#   db.sh status   running or not, and the databases
#
# The data is on the volume uyuni-search-pgdata, not in the container: removing the container loses nothing.
# Reset everything with: podman rm -f uyuni-search-db; podman volume rm uyuni-search-pgdata
# Settings (environment): UYUNI_SEARCH_DB_NAME, _VOLUME, _PORT, _IMAGE.
set -euo pipefail

name=${UYUNI_SEARCH_DB_NAME:-uyuni-search-db}
volume=${UYUNI_SEARCH_DB_VOLUME:-uyuni-search-pgdata}
port=${UYUNI_SEARCH_DB_PORT:-54320}
image=${UYUNI_SEARCH_DB_IMAGE:-registry.opensuse.org/systemsmanagement/uyuni/master/docker/containers/uyuni-master-pgsql-4eclipse}
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
psql_in_container() {
    podman exec -e PGPASSWORD=spacewalk "$name" psql -h 127.0.0.1 -U spacewalk -d postgres -Atc "$1"
}

wait_ready() {
    for _ in $(seq 1 120); do
        if [ "$(podman inspect -f '{{.State.Status}}' "$name" 2>/dev/null)" != running ]; then
            echo "container $name stopped, see: podman logs $name" >&2
            return 1
        fi
        if podman exec "$name" pg_isready -h 127.0.0.1 -q 2>/dev/null; then
            return 0
        fi
        sleep 2
    done
    echo "PostgreSQL does not accept connections, see: podman logs $name" >&2
    return 1
}

exists() {
    podman container exists "$name"
}

case ${1:-} in
init)
    if exists || podman volume exists "$volume"; then
        echo "$name or $volume exists already, use start. To start over: podman rm -f $name; podman volume rm $volume" >&2
        exit 1
    fi
    # the image runs the init script, then PostgreSQL in the foreground
    podman run -d --name "$name" -v "$volume:/var/lib/pgsql" -v "$repo:/manager:ro,Z" "$image" >/dev/null
    echo "initializing, this takes a few minutes (podman logs -f $name)"
    for _ in $(seq 1 300); do
        if podman logs "$name" 2>&1 | grep -q "upgraded to version \[uyuni-reportdb"; then
            break
        fi
        if [ "$(podman inspect -f '{{.State.Status}}' "$name")" != running ]; then
            echo "the init script failed, see: podman logs $name" >&2
            exit 1
        fi
        sleep 2
    done
    # the script now restarts PostgreSQL in the foreground, wait for that, then stop it cleanly
    sleep 10
    wait_ready
    psql_in_container "ALTER ROLE spacewalk SUPERUSER" >/dev/null 2>&1 || \
        podman exec "$name" su - postgres -c "psql -c 'ALTER ROLE spacewalk SUPERUSER'" >/dev/null
    # PostgreSQL is the main process of the container, so the container exits as soon as the shutdown is done, and
    # takes this command with it (exit code 137). That is the expected end.
    podman exec "$name" su - postgres -c "/usr/lib/postgresql/bin/pg_ctl -D /var/lib/pgsql/data -m fast -w stop" || true
    podman wait "$name" >/dev/null 2>&1 || true
    podman rm -f "$name" >/dev/null
    echo "initialized. Now: $0 start"
    ;;
start)
    if exists; then
        podman start "$name" >/dev/null
    else
        podman run -d --name "$name" --stop-timeout 150 -p "127.0.0.1:$port:5432" \
            -v "$volume:/var/lib/pgsql" -v "$here/db-entrypoint.sh:/entrypoint.sh:ro,Z" \
            --entrypoint /entrypoint.sh "$image" >/dev/null
    fi
    wait_ready
    echo "$name is up on 127.0.0.1:$port"
    ;;
stop)
    podman stop -t 150 "$name" >/dev/null
    echo "$name stopped, exit code $(podman inspect -f '{{.State.ExitCode}}' "$name") (0 = clean)"
    ;;
copies)
    for copy in susemanager_old susemanager_test; do
        psql_in_container "DROP DATABASE IF EXISTS $copy"
        psql_in_container "CREATE DATABASE $copy TEMPLATE susemanager OWNER spacewalk"
    done
    echo "susemanager_old and susemanager_test are copies of susemanager now"
    ;;
status)
    state=$(podman inspect -f '{{.State.Status}}' "$name" 2>/dev/null || echo "no container")
    echo "$name: $state"
    if [ "$state" = running ]; then
        psql_in_container "select datname from pg_database where datname like 'susemanager%' order by 1"
    fi
    ;;
*)
    sed -n '/^# The PostgreSQL/,/^set -e/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2
    exit 2
    ;;
esac
