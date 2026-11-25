#!/usr/bin/env bash
# Collect everything needed to review a GitHub PR (or validate review comments)
# into a directory using the gh CLI. Read-only: nothing is posted or modified.
#
# Usage: collect-pr.sh <PR-URL | PR-number> [-R owner/repo] [-o outdir]
#                      [--ci-logs failed|all|none]
#   Examples:
#     collect-pr.sh https://github.com/org/repo/pull/123
#     collect-pr.sh 123 -R org/repo
#     collect-pr.sh 123            # repo taken from the current git checkout
#
# CI results: the PR statuses point to Jenkins jobs. By default the console
# log and the test report of failed/errored jobs are downloaded to <outdir>/ci/
# (--ci-logs all: every finished job, none: skip). Jenkins is usually only
# reachable from the company network (VPN). Optional credentials:
#   JENKINS_USER, JENKINS_TOKEN   (HTTP basic auth)
# Logs are cut to the last MAX_CI_LOG_BYTES bytes (default 2000000).
set -euo pipefail

usage() { sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

PR=""; REPO=""; OUT=""; CI_LOGS="failed"
while [ $# -gt 0 ]; do
  case "$1" in
    -R|--repo) REPO="$2"; shift 2 ;;
    -o|--out)  OUT="$2"; shift 2 ;;
    --ci-logs) CI_LOGS="$2"; shift 2 ;;
    -h|--help) usage ;;
    *) PR="$1"; shift ;;
  esac
done
[ -n "$PR" ] || usage
case "$CI_LOGS" in failed|all|none) ;; *) echo "Invalid --ci-logs: $CI_LOGS" >&2; exit 1 ;; esac

command -v gh >/dev/null || { echo "gh not found" >&2; exit 1; }
command -v jq >/dev/null || { echo "jq not found" >&2; exit 1; }

if [[ "$PR" =~ ^https?://[^/]+/([^/]+/[^/]+)/pull/([0-9]+) ]]; then
  REPO="${BASH_REMATCH[1]}"; PR="${BASH_REMATCH[2]}"
fi
[[ "$PR" =~ ^[0-9]+$ ]] || { echo "Invalid PR: $PR" >&2; exit 1; }
[ -n "$REPO" ] || REPO=$(gh repo view --json nameWithOwner -q .nameWithOwner)

OWNER="${REPO%%/*}"; NAME="${REPO##*/}"
OUT="${OUT:-pr-${NAME}-${PR}}"
mkdir -p "$OUT/commits"
echo "Collecting $REPO#$PR into $OUT/"

# Paginated REST call, merged into one JSON array.
api_list() { gh api --paginate "$1" | jq -s 'add // []'; }
# Run a step; record failures instead of aborting (e.g. missing permissions).
step() {
  local name="$1"; shift
  if "$@" 2>>"$OUT/errors.log"; then echo "  ok   $name"; else echo "  FAIL $name (see errors.log)"; fi
}

# --- 1. Metadata, description, linked issues, labels, reviewers ---------------
step "pr.json" bash -c "gh pr view '$PR' -R '$REPO' --json \
number,title,body,author,state,isDraft,baseRefName,headRefName,baseRefOid,headRefOid,\
headRepository,headRepositoryOwner,isCrossRepository,labels,assignees,milestone,\
reviewRequests,latestReviews,reviewDecision,mergeable,mergeStateStatus,\
closingIssuesReferences,additions,deletions,changedFiles,createdAt,updatedAt,url \
> '$OUT/pr.json'"
jq -r '.body // ""' "$OUT/pr.json" > "$OUT/description.md" 2>/dev/null || true

# --- 2. Conversation, reviews, inline comments --------------------------------
step "issue-comments.json (general PR conversation)" bash -c \
  "$(declare -f api_list); api_list repos/$REPO/issues/$PR/comments > '$OUT/issue-comments.json'"
step "reviews.json (review verdicts + summary text)" bash -c \
  "$(declare -f api_list); api_list repos/$REPO/pulls/$PR/reviews > '$OUT/reviews.json'"
step "review-comments.json (inline, with diff_hunk)" bash -c \
  "$(declare -f api_list); api_list repos/$REPO/pulls/$PR/comments > '$OUT/review-comments.json'"

# Review threads: resolved/outdated state and grouping of replies.
step "review-threads.json (resolved/outdated state)" bash -c "
gh api graphql --paginate -F owner='$OWNER' -F name='$NAME' -F pr=$PR -f query='
query(\$owner:String!,\$name:String!,\$pr:Int!,\$endCursor:String){
  repository(owner:\$owner,name:\$name){ pullRequest(number:\$pr){
    reviewThreads(first:50, after:\$endCursor){
      pageInfo{hasNextPage endCursor}
      nodes{ id isResolved isOutdated isCollapsed path line startLine originalLine
        resolvedBy{login}
        comments(first:100){ nodes{ databaseId author{login} body createdAt url
          diffHunk path originalCommit{oid} commit{oid} replyTo{databaseId} } } } } } } }' \
 | jq -s '[.[].data.repository.pullRequest.reviewThreads.nodes[]]' > '$OUT/review-threads.json'"

# --- 3. Commits and changes ---------------------------------------------------
step "commits.json" bash -c \
  "$(declare -f api_list); api_list repos/$REPO/pulls/$PR/commits > '$OUT/commits.json'"
step "files.json (per-file status + patch)" bash -c \
  "$(declare -f api_list); api_list repos/$REPO/pulls/$PR/files > '$OUT/files.json'"
# Per-file diffs larger than this are replaced by a one-line note in the
# reviewable diffs (generated fixtures, lock files, ...). pr.diff stays complete.
MAX_FILE_DIFF_BYTES="${MAX_FILE_DIFF_BYTES:-200000}"
OMITTED="$OUT/omitted-large-files.txt"
: > "$OMITTED"

# stdin -> stdout; drops per-file diff sections bigger than the limit and
# records them in $OMITTED.
filter_large() {
  awk -v max="$MAX_FILE_DIFF_BYTES" -v list="$OMITTED" '
    function flush(   i) {
      if (n == 0) return
      if (sz <= max) { for (i = 1; i <= n; i++) print buf[i] }
      else {
        print "diff --git " name " [OMITTED: " sz " bytes, over limit; see pr.diff]"
        print name "\t" sz " bytes" >> list
      }
      n = 0; sz = 0
    }
    /^diff --git / { flush(); name = $3; sub(/^a\//, "", name); started = 1 }
    { if (!started) { print; next } buf[++n] = $0; sz += length($0) + 1 }
    END { flush() }'
}

step "pr.diff (full diff)" bash -c "gh pr diff '$PR' -R '$REPO' > '$OUT/pr.diff'"
step "pr-filtered.diff (large files omitted)" bash -c \
  "$(declare -f filter_large); MAX_FILE_DIFF_BYTES=$MAX_FILE_DIFF_BYTES OMITTED='$OMITTED' \
   filter_large < '$OUT/pr.diff' > '$OUT/pr-filtered.diff'"
# files.json has no 'patch' for very large diffs; flag those in files.txt.
jq -r '.[] | "\(.status)\t+\(.additions)/-\(.deletions)\t\(.filename)\(if .patch == null then "  [no patch in files.json]" else "" end)"' \
  "$OUT/files.json" > "$OUT/files.txt" 2>/dev/null || true

# One patch per commit (message + diff), numbered in PR order, large files omitted.
if [ -s "$OUT/commits.json" ]; then
  i=0
  while read -r sha; do
    i=$((i+1))
    gh api -H 'Accept: application/vnd.github.patch' "repos/$REPO/commits/$sha" 2>>"$OUT/errors.log" \
      | filter_large > "$OUT/commits/$(printf '%03d' "$i")-${sha:0:12}.patch" \
      || echo "  FAIL commit $sha"
  done < <(jq -r '.[].sha' "$OUT/commits.json")
  echo "  ok   commits/*.patch ($i commits)"
fi
sort -u -o "$OMITTED" "$OMITTED"
[ -s "$OMITTED" ] || rm -f "$OMITTED"

# --- 4. CI status -------------------------------------------------------------
HEAD_SHA=$(jq -r '.headRefOid // empty' "$OUT/pr.json" 2>/dev/null || true)
if [ -n "$HEAD_SHA" ]; then
  step "check-runs.json" bash -c \
    "gh api --paginate repos/$REPO/commits/$HEAD_SHA/check-runs \
     | jq -s '[.[].check_runs[]]' > '$OUT/check-runs.json'"
  step "commit-statuses.json" bash -c \
    "gh api repos/$REPO/commits/$HEAD_SHA/status > '$OUT/commit-statuses.json'"
fi

# --- 4b. CI logs of failed jobs -----------------------------------------------
# Statuses link to Jenkins jobs (only reachable from the company network).
# Several statuses may share one job (e.g. changelog_test/merge_enabled), so
# download per job URL. The output is stored under ci/<context>.*
MAX_CI_LOG_BYTES="${MAX_CI_LOG_BYTES:-2000000}"
JENKINS_AUTH=()
[ -n "${JENKINS_USER:-}" ] && JENKINS_AUTH=(-u "$JENKINS_USER:${JENKINS_TOKEN:-}")

# fetch_ci_job <context> <job-url>: console log + JUnit test report + job result.
fetch_ci_job() {
  local ctx="${1//[^A-Za-z0-9_.-]/_}" url="${2%/}/" base
  base="$OUT/ci/$ctx"
  curl -fsS --max-time 120 "${JENKINS_AUTH[@]}" "${url}consoleText" 2>>"$OUT/errors.log" \
    | tail -c "$MAX_CI_LOG_BYTES" > "$base.console.txt" \
    || { rm -f "$base.console.txt"; return 1; }
  curl -fsS --max-time 60 "${JENKINS_AUTH[@]}" "${url}api/json?tree=result,duration,url" \
    > "$base.job.json" 2>>"$OUT/errors.log" || rm -f "$base.job.json"
  # Only jobs publishing JUnit results have this; a 404 is normal otherwise.
  curl -fsSg --max-time 120 "${JENKINS_AUTH[@]}" \
    "${url}testReport/api/json?tree=failCount,passCount,skipCount,suites[cases[className,name,status,errorDetails,errorStackTrace]]" \
    2>/dev/null | jq '{failCount,passCount,skipCount,
      failed:[.suites[].cases[] | select(.status=="FAILED" or .status=="REGRESSION")]}' \
    > "$base.testreport.json" 2>/dev/null || rm -f "$base.testreport.json"
}

if [ "$CI_LOGS" != "none" ] && [ -s "$OUT/commit-statuses.json" ]; then
  case "$CI_LOGS" in
    failed) WANT='failure|error' ;;
    all)    WANT='failure|error|success' ;;
  esac
  mkdir -p "$OUT/ci"
  ci_fetched=0; ci_failed=0
  declare -A SEEN_URL=()
  while IFS=$'\t' read -r ctx state url; do
    [ -n "$url" ] || continue
    [[ "$url" =~ ^https?://.+/job/.+ ]] || continue   # not a Jenkins job link
    [ -z "${SEEN_URL[$url]:-}" ] || continue
    SEEN_URL[$url]=1
    if fetch_ci_job "$ctx" "$url"; then
      echo "  ok   ci/$ctx ($state)"; ci_fetched=$((ci_fetched+1))
    else
      echo "  FAIL ci/$ctx ($state): $url not reachable (VPN? set JENKINS_USER/JENKINS_TOKEN?)"
      ci_failed=$((ci_failed+1))
    fi
  done < <(jq -r --arg want "$WANT" '.statuses[]?
             | select(.state | test("^(" + $want + ")$"))
             | [.context, .state, (.target_url // "")] | @tsv' "$OUT/commit-statuses.json")
  [ "$ci_fetched$ci_failed" != "00" ] || echo "  --   no CI jobs to fetch ($CI_LOGS)"
  rmdir "$OUT/ci" 2>/dev/null || true
fi

# --- 5. Linked issue content (closing references) -----------------------------
jq -r '.closingIssuesReferences[]?.number' "$OUT/pr.json" 2>/dev/null | while read -r n; do
  [ -n "$n" ] && gh issue view "$n" -R "$REPO" --comments > "$OUT/linked-issue-$n.txt" 2>>"$OUT/errors.log" || true
done

# --- 6. Readable summary for the reviewer -------------------------------------
{
  jq -r '"# \(.title)  (#\(.number))\n\nAuthor: \(.author.login)   State: \(.state)   Draft: \(.isDraft)\nBase: \(.baseRefName) (\(.baseRefOid))\nHead: \(.headRefName) (\(.headRefOid))\nReview decision: \(.reviewDecision // "none")   Mergeable: \(.mergeable)\nLabels: \([.labels[].name] | join(", "))\nURL: \(.url)\n\n## Description\n\n\(.body // "")"' "$OUT/pr.json"

  echo; echo "## Reviews"
  jq -r '.[] | "- [\(.state)] \(.user.login) @ \(.submitted_at) (commit \(.commit_id[0:12]))\n\(.body // "" | gsub("(?m)^"; "    "))"' "$OUT/reviews.json"

  echo; echo "## General comments"
  jq -r '.[] | "- \(.user.login) @ \(.created_at):\n\(.body | gsub("(?m)^"; "    "))"' "$OUT/issue-comments.json"

  echo; echo "## Inline review threads"
  jq -r '.[] | "### \(.path):\(.line // .originalLine)  resolved=\(.isResolved) outdated=\(.isOutdated)",
    (.comments.nodes[] | "- \(.author.login // "ghost") (\(.createdAt)):\n\(.body | gsub("(?m)^"; "    "))"), ""' \
    "$OUT/review-threads.json"

  echo "## Changed files"; cat "$OUT/files.txt"
  echo; echo "## Commits"
  jq -r '.[] | "- \(.sha[0:12]) \(.commit.message | split("\n")[0])"' "$OUT/commits.json"
  echo; echo "## CI (check runs)"
  jq -r '.[] | "- \(.name): \(.status)/\(.conclusion // "-")"' "$OUT/check-runs.json" 2>/dev/null || true
  echo; echo "## CI (commit statuses)"
  jq -r '.statuses[]? | "- \(.context): \(.state) \(.target_url // "")"' "$OUT/commit-statuses.json" 2>/dev/null || true
  echo; echo "## CI logs ($CI_LOGS)"
  if [ -d "$OUT/ci" ]; then
    for f in "$OUT"/ci/*.testreport.json; do
      [ -e "$f" ] || continue
      jq -r --arg n "$(basename "$f" .testreport.json)" \
        '"- \($n): \(.failCount) failed, \(.passCount) passed, \(.skipCount) skipped",
         (.failed[]? | "    - \(.className).\(.name)")' "$f"
    done
    ls "$OUT/ci" | sed 's/^/- ci\//'
  else
    echo "(none downloaded)"
  fi
  if [ -s "$OUT/omitted-large-files.txt" ]; then
    echo; echo "## Large per-file diffs omitted from pr-filtered.diff and commits/*.patch (full diff in pr.diff)"
    sed 's/^/- /' "$OUT/omitted-large-files.txt"
  fi
} > "$OUT/SUMMARY.md" 2>>"$OUT/errors.log" || true

echo
echo "Done. Start with $OUT/SUMMARY.md"
[ -s "$OUT/errors.log" ] && echo "Some steps reported errors: $OUT/errors.log" || rm -f "$OUT/errors.log"
echo "Tip: to review in a local checkout, also run:"
echo "  git fetch upstream pull/$PR/head:pr-$PR"
