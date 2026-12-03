#!/bin/bash
# SPDX-FileCopyrightText: 2026 SUSE LLC
#
# SPDX-License-Identifier: GPL-2.0-only
#
# Entrypoint of the database container of db.sh. Starts the PostgreSQL of the data volume and stops it cleanly
# when the container is stopped. The init script of the image is not run again: it is not made to run twice.
set -u

pg_ctl() {
    su - postgres -c "/usr/lib/postgresql/bin/pg_ctl -D /var/lib/pgsql/data $*"
}

stop() {
    pg_ctl -m fast -w -t 120 stop
    exit 0
}
trap stop TERM INT

pg_ctl -w -t 600 start || exit 1
tail -f /dev/null &
wait $!
