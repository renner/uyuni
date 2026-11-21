---
name: write-changelog
description: Write and check a package changelog fragment (<package>.changes.<author>.<topic>) following the repository rules. Use when a change needs a changelog entry or one must be checked.
---

# Writing changelog entries

## Is a changelog needed?

Only for changes that are interesting for users of the software: new
features, behaviour changes, bug fixes, removed or changed
options/APIs. **Internal changes need no changelog**: refactorings,
tests, build/CI changes, code cleanups, developer-only documentation,
performance work without visible effect. If none of the changed files
needs an entry, say so instead of writing one.

The PR check (`changelog_test`) only verifies that a changelog exists, not
its format. For internal changes, mention the `[x] No changelog needed`
checkbox in the PR description (it is in the PR template).

## Which file

Never edit the consolidated `<package>.changes` file; it is merged from
the fragments at release time. Add a fragment next to it:

```
<package>.changes.<author>.<topic>
```

- `<package>` is the package owning the changed files. Packages and their
  base paths are listed in `rel-eng/packages/<package>` (for example
  `spacewalk-java` -> `java/`). The fragment goes into that base directory.
- `<author>` is the author's short name; look at existing fragments in the
  directory for the convention, or ask.
- `<topic>` is a short kebab-case description, e.g. `clm-hotfix-target-flag`.
- A change touching several packages needs a fragment in each package.
- Every package with changed files needs a fragment (the PR check
  fails otherwise), and a fragment must only be added
  for a package that has other changes in the same change.

## Format

```
- Add a hotfix flag to software targets of content lifecycle
  environments
- Create missing hotfix channels on startup
```

- Each entry starts with `- `; continuation lines are indented with exactly
  two spaces.
- **Maximum 67 characters per line**, including the `- ` and the two-space
  indent.
- Start with a capital letter (also after a sentence-ending dot).
- Space after `.` `,` `;` `:` (no `a,b`), no double spaces, no trailing
  whitespace, no empty lines, newline at the end of the file.
- No duplicate entries in a file.
- Keep entries short and user-oriented: say what changed, not which classes
  or functions. One entry per visible change.
- Trackers are written as in OBS (`bsc#1234567`, `jsc#SUMA-123`, `gh#...`).
  If used, they must also appear in the PR title or a commit message and
  vice versa. Do not invent tracker numbers.

## Quoting words that contain dots

A `.` (or `,;:`) directly followed by a non-space counts as wrong spacing.
Wrap file names, configuration keys and other dotted names in backticks (or
quotes); quoted text is exempt from the capitalization and spacing rules:

```
- Fix reading of `server.satellite.rhn_parent` from `rhn.conf`
```

Only a dot that ends a sentence stays unquoted. Version numbers such as
`5.1.2` are accepted unquoted.

## Check locally

There is no automatic checker on this branch, so verify the fragment
yourself. Run from the repository root with the fragment path:

```bash
f=java/spacewalk-java.changes.<author>.<topic>
awk 'length > 67 {print FILENAME": line "NR" is longer than 67"}' "$f"
grep -nE ' +$' "$f"                                  # trailing whitespace
grep -nE '^$' "$f"                                   # empty lines
grep -nvE '^(- [A-Z`"]|  [^ ])' "$f"                 # bad line start
sed 's/`[^`]*`//g' "$f" | grep -nE '[.,;:][^ ]'       # spacing outside backticks
grep -nE '  ' "$f" | grep -vE '^[0-9]+:  [^ ]'      # double spaces
sed 's/`[^`]*`//g' "$f" | grep -nE '[.!?] +[a-z]'     # lowercase after a dot
sort "$f" | uniq -d                                  # duplicate lines
tail -c1 "$f" | od -An -c                            # must print \n
```

Every command except the last must print nothing; the last one must print
`\n`. Version numbers such as `5.1.2` may show up in the spacing check, and
abbreviations such as `e.g. for` in the lowercase check; those are fine.
Also check by hand that the fragment is in the base directory of the right
package, and that `git status` shows no `*.changes` file modified.

## Committing

Whether to prepare commits is up to the user. Only provide commit commands
if the user asks for them; then follow the commit instructions from the
global configuration.
