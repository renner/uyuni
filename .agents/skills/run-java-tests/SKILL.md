---
name: run-java-tests
description: Run java/core JUnit tests, including database check and one-time Maven setup. Use when running or verifying Java tests.
allowed-tools: Bash(mvn *) Bash(make *) Bash(grep *) Bash(getent *) Bash(mkdir *) Bash(echo *) Bash(*/scripts/check-db.sh)
---

# Running Java unit tests

JUnit tests in `java/core` need a PostgreSQL test database. Run all commands
from the repository root.

## 1. Check the database

The database runs in a container. First check whether the test config
exists and the database is reachable:

```bash
.agents/skills/run-java-tests/scripts/check-db.sh
```

It reads `db_host` from `rhn.conf` (`host.containers.internal` in a
sandbox, `localhost` otherwise) and prints `db-ok` if the database
answers. If it succeeds, continue with step 2.

Otherwise the database has to be started. In a sandbox (for example a
podman-based sandbox), containers usually cannot be started and `localhost`
is not the host, so the user must start it on the host (ask them; do not
try to start containers):

```bash
make -C java -f Makefile.docker confighost podmanrun
```

`confighost` writes the git-ignored `java/buildconf/test/rhn.conf` with
`db_host` and `report_db_host` set to `host.containers.internal`. If the
database is already running but the config is missing or points to
localhost, regenerate only the config:

```bash
make -C java -f Makefile.docker confighost
```

Outside a sandbox, `make -C java -f Makefile.docker` pulls the image,
writes `rhn.conf` for localhost and runs the database in the foreground on
localhost:5432; keep it running in a separate terminal while tests run.

Repeat the check above afterwards.

## 2. One-time Maven setup

Needed once per checkout (or when the branding/parent version changes);
otherwise `core` fails with `Could not find artifact ...branding:jar:<version>`.

```bash
mvn -q -f microservices/uyuni-java-parent --non-recursive install
mvn -q -f branding install
mvn -q -f java --non-recursive initialize
```

Network access to Maven Central works in the sandbox. Do not use `-o`
(offline): plugins such as `maven-source-plugin` are not cached.

The `initialize` step runs `obs-to-maven`, which downloads dependencies
into `java/repository/manager-52` from `download.suse.de`. That host may
not be reachable from a sandbox (it fails with `Name or service not known`).
If `java/repository/manager-52` already exists, the step does nothing.

Check whether the host is reachable:

```bash
getent hosts download.suse.de && echo suse-ok
```

- If it is reachable, or no sandbox is used, run all three commands
  yourself.
- If it is not reachable, do not try to work around it. Ask the user to
  run the three commands above outside the sandbox, from the repository
  root, with access to `download.suse.de` (for example over VPN), and print
  them for the user. Continue once `java/repository/manager-52` exists
  (about 50M).

Add `-Dobs-to-maven.force=true` to the `initialize` command only to
refresh an existing `java/repository`.

## 3. Run the tests

```bash
mvn -f java/core test -DskipTests=false -Dtest=<TestClass>
# single method:
mvn -f java/core test -DskipTests=false -Dtest=<TestClass>#<method>
```

The run takes minutes. Run it detached (in Claude Code with the Bash
tool's `run_in_background`, otherwise in a separate terminal or with `&`)
and write the output to a log file in the git-ignored `target/` directory
instead of piping it through `tail`, which would hide the failure details:

```bash
mkdir -p java/core/target
mvn -f java/core test -DskipTests=false -Dtest=<TestClass> > java/core/target/test-run.log 2>&1
echo "exit code: $?"
```

Then check the result:

```bash
grep -E 'Tests run:|FAIL|ERROR|BUILD' java/core/target/test-run.log
```

Look for `Tests run: N, Failures: F, Errors: E` and `BUILD SUCCESS`. For
failing tests, read the per-class reports in
`java/core/target/surefire-reports/` (`<package>.<TestClass>.txt` has the
assertion messages and stack traces).

## Notes

- Run the narrowest test class first; widen only if the change crosses modules.
- Report honestly if tests could not run (DB unreachable, build failure).
