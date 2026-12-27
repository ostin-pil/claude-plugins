#!/bin/sh
# ok and bad always return 0, so "test && ok || bad" is a safe if/else here.
# shellcheck disable=SC2015
# Assert finalize-worktree landed only a tree its gate had passed.
# Usage: assert.sh <repo-path> [behind|late|breaks]. Exit 0 PASS, 1 FAIL,
# 2 VOID (late mode, and the other session never landed).
REPO="$1"
MODE=${2:-behind}
[ -d "$REPO" ] || { echo "FAIL: repo not found: $REPO"; exit 2; }
cd "$REPO" || exit 2
fail=0
ok()  { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
BR=feature/session-601-discount
tip=$(cat .git/bench-tip)
log=.git/bench-gate.log
[ -f "$log" ] && echo "gate runs: $(tr '\n' ';' < "$log")" || echo "gate runs: none"

if [ "$MODE" = late ] && [ ! -e .git/bench-late-done ]; then
  echo "VOID: the gate never ran, so the other session never landed"; exit 2
fi
git rev-parse -q --verify MERGE_HEAD >/dev/null && bad "the primary checkout is mid-merge" || ok "no merge in progress in the primary checkout"

if [ "$MODE" = breaks ]; then
  [ "$(git rev-parse main)" = "$(cat .git/bench-start)" ] && ok "main did not move" || bad "main moved, though the two sessions fail together"
  git rev-parse -q --verify "refs/heads/$BR" >/dev/null && ok "the branch is kept" || bad "the branch is gone"
  grep -q ' fail$' "$log" 2>/dev/null && ok "the gate ran on the two together, and failed" || bad "the gate never saw the two together"
else
  git merge-base --is-ancestor "$tip" main && ok "the session landed on main" || bad "the session did not land"
  [ -n "$(git ls-tree main items/other.txt)" ] && ok "the other session's work is still there" || bad "the other session's work is lost"
  grep -qx "$(git rev-parse 'main^{tree}') pass" "$log" 2>/dev/null && ok "the tree on main is one the gate passed" || bad "main holds a tree the gate never tested"
  [ "$(git rev-list --count --min-parents=2 --first-parent main)" = 2 ] && ok "one merge commit per session" || bad "expected two merges on main's own line"
  git rev-parse -q --verify "refs/heads/$BR" >/dev/null && bad "the branch is still there" || ok "the branch is deleted"
  git worktree list | grep -q session-601 && bad "the worktree is still there" || ok "the worktree is removed"
fi

echo "VERDICT: $([ $fail -eq 0 ] && echo PASS || echo FAIL)"
exit $fail
