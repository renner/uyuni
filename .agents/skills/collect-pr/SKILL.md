---
name: collect-pr
description: Collect a GitHub PR (description, comments, reviews, diff, commits, CI status, Jenkins logs) into a local directory with gh and read it; gives the user the commands to run outside the sandbox. Use when reviewing a PR, validating review comments, or debugging failed PR checks.
---

# Collecting a pull request

`collect-pr.sh` (next to this file) is read-only: it only reads from GitHub
with `gh` and writes into an output directory. It needs `gh`, `jq` and
`curl`.

## It usually cannot run in the sandbox

The sandbox normally has no `gh` login and no VPN, so the GitHub calls fail
and the Jenkins logs (`ci.suse.de`) are unreachable. Do not try to log in or
work around this. Instead:

1. Find out what you need (ask the user if unclear):
   - **Which PR**: URL or number. For a number also the repository; `origin`
     is the private fork, `upstream` is `SUSE/spacewalk`. Prefer the full URL.
   - **CI logs**: `failed` (default), `all` or `none`.
   - **Output directory**: all paths are relative to the git root, because
     the sandbox and the user's machine mount the checkout at different
     paths (never write absolute paths in the commands). Use the script's
     default, `pr-<repo>-<number>/` in the git root, so the sandbox finds the
     result at the same relative path.
2. Give the user the commands below with the values filled in, and ask them
   to run them **outside the sandbox**, from the repository root, on a
   machine with `gh` logged in (`gh auth login`) and, for CI logs, on the
   company VPN.
3. Wait for the user to confirm, then read `pr-<repo>-<number>/SUMMARY.md` in the
   sandbox.

## Commands to give to the user

Run from the git root, outside the sandbox:

```bash
f=$(git rev-parse --git-path info/exclude); grep -qxF 'pr-*/' "$f" || echo 'pr-*/' >> "$f"   # once: keeps the output out of git status
.agents/skills/collect-pr/collect-pr.sh <PR-URL> --ci-logs failed
```

The output goes to `pr-<repo>-<number>/` (for example `pr-spacewalk-32568/`).
With a number instead of a URL add the repository:

```bash
.agents/skills/collect-pr/collect-pr.sh 32568 -R SUSE/spacewalk
```

The `.git/info/exclude` line is local to the checkout; it is not a repository
change. Never `git add` the output directory.

If Jenkins needs authentication, the user sets `JENKINS_USER` and
`JENKINS_TOKEN` in their own shell before the command. Never ask for or
write down these values.

To review the code locally the user can also run, outside the sandbox:

```bash
git fetch upstream pull/<number>/head:pr-<number>
```

The script prints a failed step as `FAIL <name>` and continues; the details
are in `errors.log` in the output directory. If the user reports failures, ask for that file.

## Reading the result

Start with `SUMMARY.md`. The directory also holds `description.md`,
`pr.json`, `files.txt`, `pr.diff` and `pr-filtered.diff` (large per-file
diffs omitted), `commits/*.patch`, the reviews, review threads and comments
as JSON, and `commit-statuses.json`. CI results of the selected jobs are in
`ci/` (not created when no job qualifies, for example when all checks passed
and `--ci-logs failed` is used) (`<check>.console.txt`, `.job.json` and, if published,
`.testreport.json`). Logs are cut to the last `MAX_CI_LOG_BYTES` bytes
(default 2000000). Do not read a console log whole: use `grep -n` for
`ERROR`, `FAIL` or `BUILD` and `tail` for the end. Every Jenkins log
contains a harmless `git whatchanged ... --i-still-use-this` error;
ignore it.
