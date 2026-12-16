<!--
SPDX-FileCopyrightText: 2026 SUSE LLC

SPDX-License-Identifier: GPL-2.0-only
-->

# Comparing the old and the new search server

Seeds a database with data, runs the old `rhn-search` and `uyuni-search` on it, replays the queries of the Java
helpers against both and compares the returned ids. Run all commands from the repository root. The state (indexes,
logs, downloaded metadata) is in `$GOLDEN_HOME`, by default `~/.local/share/uyuni-search-golden`, and the database
is on a podman volume. Both survive a reboot, unlike `/tmp`, which is memory on many systems.

```bash
cd search-server/uyuni-search/golden
```

## First time

1. Create the database (the dev container image with the schema of this checkout, about 3 minutes) and start it:

   ```bash
   ./db.sh init && ./db.sh start
   ```

2. Seed it. This empties the search related tables first, never use a real database:

   ```bash
   podman exec -i -e PGPASSWORD=spacewalk uyuni-search-db psql -h 127.0.0.1 -U spacewalk -d susemanager \
     -v ON_ERROR_STOP=1 < seed.sql
   ```

3. **Optional, real data instead of the regular synthetic names.** Download the metadata of openSUSE Leap
   15.6 and 16.0 (needs `zstd`, about 2.5 GB), and replace the packages, errata and CVEs of the seed with
   322000 real packages and 5000 advisories. Systems, devices, tags and users stay synthetic:

   ```bash
   export GOLDEN_HOME=${GOLDEN_HOME:-$HOME/.local/share/uyuni-search-golden}
   real/fetch.sh $GOLDEN_HOME/realdata
   real/load.py $GOLDEN_HOME/realdata > $GOLDEN_HOME/realdata/load.sql
   podman exec -i -e PGPASSWORD=spacewalk uyuni-search-db psql -h 127.0.0.1 -U spacewalk -d susemanager \
     -v ON_ERROR_STOP=1 < $GOLDEN_HOME/realdata/load.sql
   ```

4. Make the database copies. The old server keeps its checkpoints in the table `rhnIndexerWork`, and a copy of them
   without its index makes it believe that everything is indexed. uyuni-search has its own rows there (spec section
   3.4), but it still keeps the comparison clean to give the old server its own copy. The unit tests of the project
   get a third one, they empty the tables they use. Do this again after every change of the data, with both servers
   stopped:

   ```bash
   ./servers.sh stop && ./db.sh copies
   ```

5. Start both servers. The new one indexes 322000 packages in under 2 minutes, the old one needs about 12:

   ```bash
   ./servers.sh start-new && ./servers.sh start-old
   ./servers.sh status
   ```

   The new server is ready when the status shows `firstRunComplete":true` for all indexes. The old one is ready when
   `$GOLDEN_HOME/old-search/log/rhn_search.log` has a line `Deleted 0 records from index <xccdfIdent>` and no new
   `Indexing package` lines appear. Its log is in UTC.

6. Compare. The first lines show one request each, `same` or `DIFF`, with the hit counts of both servers and the ids
   found by only one of them. The last line is the summary. `--only TEXT` selects requests, `--verbose` shows the ids
   of identical requests too. With real data, add `--real`, and measure recall and noise for real and misspelled
   package names:

   ```bash
   ./compare.py                                 # synthetic packages and errata
   ./compare.py --real $GOLDEN_HOME/realdata    # queries made from the real names
   real/measure.py $GOLDEN_HOME/realdata
   ```

The old server runs out of memory on searches that return tens of thousands of hits and then answers nothing,
`compare.py` reports that as `no answer`.

## After a reboot

```bash
./db.sh start && ./servers.sh start-new && ./servers.sh start-old
```

Nothing is rebuilt: the database is on the volume, the new index in `$GOLDEN_HOME` is used as it is (it catches up
with changes within 5 minutes), the old server is started again with its index.

## Before a reboot, or to stop

```bash
./servers.sh stop && ./db.sh stop
```

`db.sh stop` stops PostgreSQL with a fast shutdown first and reports the exit code of the container, 0 means clean.
The init script of the dev container image cannot do this, it runs PostgreSQL as the child of a shell that does not
pass on SIGTERM, and it fails when it is started a second time. `db.sh` therefore runs it only once (`init`) and
starts PostgreSQL from the volume with its own entrypoint after that.

## Run the unit tests of the project against the database

```bash
UYUNI_SEARCH_TEST_DB=jdbc:postgresql://127.0.0.1:54320/susemanager_test mvn -f search-server/uyuni-search verify
```

Always the `susemanager_test` copy. The tests empty the tables they use, on `susemanager` they destroy the data of the
comparison.

## Start over

```bash
./servers.sh stop; podman rm -f uyuni-search-db old-search; podman volume rm uyuni-search-pgdata
rm -rf ~/.local/share/uyuni-search-golden
```
