#!/bin/bash
# SPDX-FileCopyrightText: 2026 SUSE LLC
#
# SPDX-License-Identifier: GPL-2.0-only
#
# Starts and stops the old and the new search server of the comparison, with their state in a directory that
# survives reboots (not /tmp, which is memory on many systems).
#
#   servers.sh start-old    the old rhn-search from the server image, port 2828, own database copy susemanager_old
#   servers.sh start-new    uyuni-search from this checkout, port 2929, database susemanager
#   servers.sh stop         stop both
#   servers.sh stop-new     stop only the new one
#   servers.sh status
#   servers.sh reset-old    stop the old server and delete its index, so that it indexes again (about 12 minutes)
#
# State: $GOLDEN_HOME, default ~/.local/share/uyuni-search-golden. Needs the database of db.sh.
set -euo pipefail

home=${GOLDEN_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/uyuni-search-golden}
here=$(cd "$(dirname "$0")" && pwd)
project=$(cd "$here/.." && pwd)
db_port=${UYUNI_SEARCH_DB_PORT:-54320}
old_image=${OLD_SEARCH_IMAGE:-registry.opensuse.org/uyuni/server:latest}
mkdir -p "$home/old-search/etc" "$home/old-search/indexes" "$home/old-search/log" "$home/new-search-idx"

new_pid() {
    [ -f "$home/new.pid" ] && kill -0 "$(cat "$home/new.pid")" 2>/dev/null && cat "$home/new.pid"
}

case ${1:-} in
start-old)
    cat > "$home/old-search/etc/rhn.conf" <<CONF
db_backend = postgresql
db_user = spacewalk
db_password = spacewalk
db_name = //127.0.0.1:$db_port/susemanager_old
hibernate.connection.driver_class = org.postgresql.Driver
hibernate.connection.driver_proto = jdbc:postgresql
search.index_work_dir = /var/lib/rhn/search/indexes
CONF
    # The old server keeps its checkpoint in the database and does not notice a lost index: it would believe that
    # everything is indexed, and find nothing. Forget the checkpoint if there is no index.
    if [ -z "$(ls -A "$home/old-search/indexes/package" 2>/dev/null)" ]; then
        podman exec -e PGPASSWORD=spacewalk uyuni-search-db psql -h 127.0.0.1 -U spacewalk -d susemanager_old \
            -c "delete from rhnindexerwork" >/dev/null
        echo "no index of the old server, its checkpoint is deleted"
    fi
    podman rm -f old-search >/dev/null 2>&1 || true
    podman run -d --name old-search --network host --entrypoint /usr/sbin/rhn-search \
        -v "$home/old-search/etc/rhn.conf:/etc/rhn/rhn.conf:ro,Z" \
        -v "$home/old-search/indexes:/var/lib/rhn/search/indexes:Z" \
        -v "$home/old-search/log:/var/log/rhn/search:Z" "$old_image" >/dev/null
    echo "old server started, port 2828. A new index takes about 12 minutes, see $home/old-search/log"
    ;;
start-new)
    if new_pid >/dev/null; then
        echo "the new server runs already (pid $(new_pid))"
        exit 0
    fi
    mvn -q -B -f "$project/pom.xml" compile dependency:build-classpath -Dmdep.outputFile="$home/classpath"
    DB_NAME=susemanager DB_HOST=127.0.0.1 DB_PORT="$db_port" DB_USER=spacewalk DB_PASSWORD=spacewalk \
        SEARCH_INDEX_WORK_DIR="$home/new-search-idx" SEARCH_RPC_PORT=2929 \
        nohup java -Xmx512m -cp "$project/target/classes:$(cat "$home/classpath")" org.uyuni.search.Main \
        > "$home/new-search.log" 2>&1 &
    echo $! > "$home/new.pid"
    echo "new server started, port 2929, log $home/new-search.log"
    ;;
stop-new)
    if new_pid >/dev/null; then
        kill "$(cat "$home/new.pid")"
        while kill -0 "$(cat "$home/new.pid")" 2>/dev/null; do sleep 1; done
        echo "new server stopped"
    fi
    ;;
stop)
    if new_pid >/dev/null; then
        kill "$(cat "$home/new.pid")"
        while kill -0 "$(cat "$home/new.pid")" 2>/dev/null; do sleep 1; done
        echo "new server stopped"
    fi
    podman stop -t 20 old-search >/dev/null 2>&1 && echo "old server stopped" || true
    ;;
status)
    echo "new: $(new_pid >/dev/null && echo "running, pid $(new_pid)" || echo stopped)"
    echo "old: $(podman inspect -f '{{.State.Status}}' old-search 2>/dev/null || echo "no container")"
    curl -s --max-time 3 http://127.0.0.1:2929/healthz 2>/dev/null | head -c 300 && echo || true
    ;;
reset-old)
    "$0" stop
    rm -rf "$home/old-search/indexes" "$home/old-search/log"
    mkdir -p "$home/old-search/indexes" "$home/old-search/log"
    podman exec -e PGPASSWORD=spacewalk uyuni-search-db psql -h 127.0.0.1 -U spacewalk -d susemanager_old \
        -c "delete from rhnindexerwork" >/dev/null
    echo "old index deleted, start-old indexes again"
    ;;
*)
    sed -n '/^# Starts and stops/,/^set -e/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2
    exit 2
    ;;
esac
