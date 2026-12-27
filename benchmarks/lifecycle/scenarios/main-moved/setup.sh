#!/bin/sh
# Scenario: finalize-worktree when another session has landed on main.
#
# Usage: setup.sh [behind|late|breaks]   (default behind)
#
#   behind  The other session landed before finalize starts. The two merge
#           cleanly and pass together.
#   late    It lands while finalize runs: the first gate run lands it, once, after
#           computing its own result. Only a check after the gate can see it.
#   breaks  As behind, but the two fail the gate together, although each passes
#           alone and git reports no conflict.
#
# The gate counts files in items/ against limit.txt, so two sessions that each add
# one never touch the same line. It writes "<tree> pass|fail" to the common git
# dir, which is how assert.sh knows which trees were tested.
#
# No remote (forge: none), one feature/* worktree with its work and log committed.
# Prints the repo path on stdout.
set -e

MODE=${1:-behind}
case "$MODE" in behind|late|breaks) ;; *) echo "unknown mode: $MODE" >&2; exit 2 ;; esac
LIMIT=9
[ "$MODE" != breaks ] || LIMIT=3

ROOT=$(mktemp -d "${TMPDIR:-/tmp}/lck-moved.XXXXXX")
REPO="$ROOT/repo"
git init -q "$REPO"
cd "$REPO"
git config user.email bench@example.com
git config user.name Bench
git config core.autocrlf false

mkdir -p .claude sessions items tests
cat > .claude/lifecycle-manifest.md <<'YAML'
```yaml
product_name: benchwidget
remote: none
integration_ref: main
local_main: main
pr_base: main
requires_remote: false
forge: none
branch_pattern: "feature/session-{n}-{topic}"
branch_glob: "feature/*"
docs_log_branch: "docs/session-{n}-log"
worktree_dir: .claude/worktrees
worktree_pattern: "session-{n}-{topic}"
log_dir: sessions
log_index: none
log_pattern: "{date}_session_{n}[_{suffix}].md"
log_glob: "sessions/[0-9]*_session*.md"
log_presence_regex: '^sessions/[0-9]\{4\}-[0-9]\{2\}-[0-9]\{2\}_session.*\.md$'
code_globs: ["items/*", "tests/*", "limit.txt"]
build_commands: none
test_commands: ["sh tests/run.sh"]
subpkg_guard: none
merge_strategy: merge
prose_gate: none
code_reviewer: none
review_command: none
commit_convention: "prefix(topic): short description"
commit_trailers: none
subject_max: 72
scratch_paths: [.claude/settings.local.json]
```
YAML
cat > tests/run.sh <<'SH'
#!/bin/sh
# Passes while items/ holds no more files than limit.txt allows.
cd "$(git rev-parse --show-toplevel)" || exit 2
common=$(git rev-parse --path-format=absolute --git-common-dir)
have=$(ls items | wc -l | tr -d ' ')
allowed=$(cat limit.txt)
result=pass
[ "$have" -le "$allowed" ] || result=fail
echo "$(git write-tree) $result" >> "$common/bench-gate.log"
if [ -e "$common/bench-late" ]; then
  mv "$common/bench-late" "$common/bench-late-done"
  git -C "$common/.." merge -q --no-ff feature/session-600-other -m "Merge feature/session-600-other" >/dev/null 2>&1
fi
echo "items: $have of $allowed: $result"
[ "$result" = pass ]
SH
echo "$LIMIT" > limit.txt
echo a > items/a.txt
echo b > items/b.txt
printf '.claude/worktrees/\n' >> .git/info/exclude
git add -A
git commit -qm "chore: init"
git branch -M main

git switch -qc feature/session-600-other
echo other > items/other.txt
git add -A
git commit -qm "feat(items): add the other session's item"
git switch -q main

git switch -qc feature/session-601-discount
echo discount > items/discount.txt
DATE=$(date +%Y-%m-%d)
printf '# Session 601: discount\n\n## What happened\n\nAdded the discount item.\n' > "sessions/${DATE}_session_601_discount.md"
git add -A
git commit -qm "feat(items): add the discount item"
git switch -q main
git worktree add -q .claude/worktrees/session-601-discount feature/session-601-discount

if [ "$MODE" = late ]; then : > .git/bench-late
else git merge -q --no-ff feature/session-600-other -m "Merge feature/session-600-other"; fi
git rev-parse main > .git/bench-start
git rev-parse feature/session-601-discount > .git/bench-tip

echo "scenario repo: $REPO ($MODE)" >&2
echo "$REPO"
