#!/usr/bin/env bash
# Check that the Java test config exists and its PostgreSQL database is reachable.
# Run from the repository root. Exit code 0 means ready.
set -u

conf=java/buildconf/test/rhn.conf
[ -f "$conf" ] || { echo "no $conf; see step 1 of the skill"; exit 1; }

host=$(awk -F' *= *' '$1 == "db_host" {print $2; exit}' "$conf")
[ -n "$host" ] || { echo "no db_host in $conf"; exit 1; }

echo "db_host: $host"
if timeout 20 bash -c "</dev/tcp/$host/5432"; then
  echo db-ok
else
  echo "database not reachable at $host:5432"
  exit 1
fi
