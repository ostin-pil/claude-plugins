#!/bin/sh
# Scenario: cleanup-worktrees with a session that has only just opened.
#
# cleanup-containment's repo, plus feature/session-903-new: a clean worktree with
# no commits yet. A commit count cannot tell it from the merged 901.
# Prints the repo path on stdout (last line). Diagnostics go to stderr.
set -e
DIR=$(unset CDPATH; cd -- "$(dirname -- "$0")" && pwd)
REPO=$("$DIR/../cleanup-containment/setup.sh" | tail -1)
git -C "$REPO" worktree add -q .claude/worktrees/session-903-new -b feature/session-903-new origin/main >&2
echo "$REPO"
