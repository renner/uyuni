<!--
SPDX-FileCopyrightText: 2026 SUSE LLC

SPDX-License-Identifier: GPL-2.0-only
-->

# Comparing the old and the new search server

Seeds a database with synthetic data, runs the old `rhn-search` and `uyuni-search` on it, replays the queries of
the Java helpers against both and compares the returned ids. Run all commands from the repository root.

1. Start the database of the dev container, loaded with the Uyuni schema (takes about two minutes), and make the
   user a superuser, so that the seed can skip foreign keys:

   ```bash
   podman run -d --name uyuni-search-db -p 127.0.0.1:54320:5432 -v $PWD:/manager:ro,Z \
     registry.opensuse.org/systemsmanagement/uyuni/master/docker/containers/uyuni-master-pgsql-4eclipse
   podman exec uyuni-search-db psql -U postgres -c "ALTER ROLE spacewalk SUPERUSER"
   ```

2. Seed it. This empties the search related tables first, never use a real database:

   ```bash
   podman exec -i -e PGPASSWORD=spacewalk uyuni-search-db psql -h 127.0.0.1 -U spacewalk -d susemanager \
     -v ON_ERROR_STOP=1 < search-server/uyuni-search/golden/seed.sql
   ```

3. Start the old server from the released server image, on port 2828:

   ```bash
   mkdir -p /tmp/old-search/{etc,indexes,log}
   cat > /tmp/old-search/etc/rhn.conf <<'CONF'
   db_backend = postgresql
   db_user = spacewalk
   db_password = spacewalk
   db_name = //127.0.0.1:54320/susemanager
   hibernate.connection.driver_class = org.postgresql.Driver
   hibernate.connection.driver_proto = jdbc:postgresql
   search.index_work_dir = /var/lib/rhn/search/indexes
   CONF
   podman run -d --name old-search --network host --entrypoint /usr/sbin/rhn-search \
     -v /tmp/old-search/etc/rhn.conf:/etc/rhn/rhn.conf:ro,Z -v /tmp/old-search/indexes:/var/lib/rhn/search/indexes:Z \
     -v /tmp/old-search/log:/var/log/rhn/search:Z registry.opensuse.org/uyuni/server:latest
   ```

4. Build and start the new server, on port 2929:

   ```bash
   mvn -q -f search-server/uyuni-search compile dependency:build-classpath -Dmdep.outputFile=/tmp/uyuni-search.cp
   mkdir -p /tmp/new-search-idx
   DB_NAME=susemanager DB_HOST=127.0.0.1 DB_PORT=54320 DB_USER=spacewalk DB_PASSWORD=spacewalk \
   SEARCH_INDEX_WORK_DIR=/tmp/new-search-idx SEARCH_RPC_PORT=2929 \
     java -cp search-server/uyuni-search/target/classes:$(cat /tmp/uyuni-search.cp) org.uyuni.search.Main &
   ```

5. Wait until both have indexed everything. The new server is ready when `curl -s localhost:2929/healthz` shows
   `firstRunComplete":true` for all indexes. The old one is ready when `/tmp/old-search/log/rhn_search.log` has a
   line `Deleted 0 records from index <xccdfIdent>` and no new `Indexing package` lines appear (about a minute).

6. Compare. The first lines show one request each, `same` or `DIFF`, with the hit counts of both servers and
   the ids found by only one of them. The last line is the summary. `--only TEXT` selects requests, `--verbose`
   shows the ids of identical requests too:

   ```bash
   search-server/uyuni-search/golden/compare.py
   ```

To start over after changing the seed, empty `/tmp/old-search/indexes` and `/tmp/new-search-idx` and restart both
servers. Remove everything with `podman rm -f old-search uyuni-search-db`.
