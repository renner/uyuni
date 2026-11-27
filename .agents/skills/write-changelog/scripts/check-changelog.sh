#!/usr/bin/env bash
# Check a changelog fragment against the repository format rules.
# Usage: check-changelog.sh <fragment> [<fragment> ...]   (run from the repo root)
# Prints each problem with the check name; exit code 1 if any problem was found.
# Version numbers such as 5.1.2 may show up in the spacing check, and
# abbreviations such as "e.g. for" in the lowercase check; those are fine.
set -u
shopt -s lastpipe   # run the last pipeline stage (report) in this shell so status persists

[ $# -ge 1 ] || { echo "usage: $0 <fragment> ..." >&2; exit 2; }

status=0
report() { # <check name>; reads problems from stdin
  local out
  out=$(cat)
  if [ -n "$out" ]; then
    echo "FAIL $1:"
    echo "$out" | sed 's/^/  /'
    status=1
  fi
}

for f in "$@"; do
  echo "== $f"
  [ -f "$f" ] || { echo "FAIL missing file"; status=1; continue; }
  awk 'length > 67 {print "line " NR " is longer than 67"}' "$f" | report "line length"
  grep -nE ' +$' "$f" | report "trailing whitespace"
  grep -nE '^$' "$f" | report "empty lines"
  grep -nvE '^(- [A-Z`"]|  [^ ])' "$f" | report "line start"
  sed 's/`[^`]*`//g' "$f" | grep -nE '[.,;:][^ ]' | report "spacing outside backticks"
  grep -nE '  ' "$f" | grep -vE '^[0-9]+:  [^ ]' | report "double spaces"
  sed 's/`[^`]*`//g' "$f" | grep -nE '[.!?] +[a-z]' | report "lowercase after a dot"
  sort "$f" | uniq -d | report "duplicate lines"
  [ "$(tail -c1 "$f" | od -An -c | tr -d ' ')" = '\n' ] || { echo "FAIL missing newline at end of file"; status=1; }
done
[ $status -eq 0 ] && echo "ok"
exit $status
