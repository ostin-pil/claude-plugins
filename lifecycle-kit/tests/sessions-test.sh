#!/bin/sh
# Cases for bin/lifecycle-sessions.sh. Builds scratch repositories in a temp folder
# and deletes them. Run from anywhere:
#   sh lifecycle-kit/tests/sessions-test.sh [<group>...]
# Prints each failure and a count, and exits 1 if any case failed. The groups are
# independent and run side by side; one that dies in its setup counts as a failure.

tool=$(unset CDPATH; cd -- "$(dirname -- "$0")/../bin" && pwd)/lifecycle-sessions.sh
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "${tmp:?}"' EXIT
now=$(date +%s)
export GIT_CONFIG_COUNT=5 \
  GIT_CONFIG_KEY_0=user.name GIT_CONFIG_VALUE_0=t GIT_CONFIG_KEY_1=user.email GIT_CONFIG_VALUE_1=t@example.com \
  GIT_CONFIG_KEY_2=core.autocrlf GIT_CONFIG_VALUE_2=false GIT_CONFIG_KEY_3=init.defaultBranch GIT_CONFIG_VALUE_3=main \
  GIT_CONFIG_KEY_4=advice.detachedHead GIT_CONFIG_VALUE_4=false
g() { git "$@" >/dev/null 2>&1 || { echo "setup failed: git $*"; exit 2; }; }
ago() { GIT_COMMITTER_DATE="$((now - $1 * 3600)) +0000"; export GIT_COMMITTER_DATE; }   # ago <hours>
work() { echo "$1" > "$1.txt"; g add "$1.txt"; g commit -m "add $1"; }

check() {                                # check <case> <wanted> <got>
  n=$((n+1))
  if [ "$3" = "$2" ]; then echo pass > "$tmp/result.$group.$n"
  else printf 'FAIL %s\n--- got\n%s\n--- want\n%s\n' "$1" "$3" "$2" > "$tmp/result.$group.$n"; fi
}
at() { (cd "$1" || exit 2; shift; "$@" 2>&1; echo "rc=$?"); }
run() { at "$repo" sh "$tool" "$@"; }

# A clone with a remote, for the groups to copy.
g init --bare "$tmp/seed.git"
g init "$tmp/seed"; cd "$tmp/seed" || exit 2
g remote add origin "$tmp/seed.git"
mkdir -p .claude sessions
cat > .claude/lifecycle-manifest.md <<'EOF'
remote: origin
integration_ref: origin/main   # the remote's
local_main: main
branch_pattern: "feature/session-{n}-{topic}"   # {n} is the number
worktree_dir: .claude/worktrees
worktree_pattern: "session-{n}-{topic}"
orphan_branch_globs: ["feature/session-*", "worktree-agent-*"]
log_dir: sessions
log_pattern: "{date}_session_{n}[_{suffix}].md"
scratch_paths: [.claude/settings.local.json, build/]
EOF
echo .claude/worktrees/ >> .git/info/exclude
echo log > sessions/2026-01-02_session_3.md
g add -A; g commit -m "start"; g push -u origin main
fresh() {                                # fresh <name>: a remote and clone of its own
  cp -R "$tmp/seed.git" "$tmp/$1.git"; cp -R "$tmp/seed" "$tmp/$1"; repo=$tmp/$1; cd "$repo" || exit 2
  g remote set-url origin "$repo.git"; g fetch origin
  top=$(git rev-parse --show-toplevel)
}

numbers() {
  fresh numbers
  check "the logs' highest number, plus one" "4
rc=0" "$(run next)"
  g branch docs/session-6-log
  check "a branch outside the pattern's folder still counts" "7
rc=0" "$(run next)"
  g branch -D docs/session-6-log
  g switch -c feature/session-7-gone; work seven; g switch main
  g merge --no-ff feature/session-7-gone -m "Merge feature/session-7-gone"
  g branch -D feature/session-7-gone; g push origin main
  g clone "$repo.git" "$tmp/other"
  (cd "$tmp/other" && g switch -c feature/session-8-elsewhere && g push origin feature/session-8-elsewhere) || exit 2
  check "a deleted branch, and one another clone pushed" "9
rc=0" "$(run next)"

  echo stray > stray.txt; g add stray.txt; g commit -m "a stray commit on main"
  got=$(run new gate)
  check "asking took nothing, and new says what it opened, in git's words too" "Preparing worktree (new branch 'feature/session-9-gate')
session: 9
branch: feature/session-9-gate
path: $top/.claude/worktrees/session-9-gate
rc=0" "$(printf '%s\n' "$got" | grep -vE '^(HEAD is now|branch .* set up to track)')"
  check "it starts at the integration ref, not the local main" "$(git rev-parse origin/main)" "$(git rev-parse feature/session-9-gate)"
  g worktree remove .claude/worktrees/session-9-gate; g branch -D feature/session-9-gate
  check "a number is not given out twice, even with its branch gone" "10
rc=0" "$(run next)"
  check "--branch switches this checkout, and another clone counts what was pushed" "feature/session-9-here" "$(
    at "$tmp/other" sh "$tool" new here --branch >/dev/null; git -C "$tmp/other" branch --show-current)"
}

contention() {
  fresh contention
  # Different topics at once: git alone would let every one of them take 4.
  for t in p q r s; do (run new "$t" > "$tmp/new.$t") & done; wait
  check "four sessions opening at once get four numbers" "4 5 6 7 " "$(cat "$tmp"/new.? | sed -n 's/^session: //p' | sort -n | tr '\n' ' ')"
  check "and four branches" "4" "$(git branch --list 'feature/session-[4-7]-?' | grep -c .)"
}

failures() {
  fresh failures
  mkdir -p .claude/worktrees/session-4-full; echo x > .claude/worktrees/session-4-full/x
  check "a folder in the way: no branch, and the number is given back" "lifecycle-sessions: $top/.claude/worktrees/session-4-full is in the way; nothing was created, and number 4 is free again
rc=2
4" "$(run new full; run next | head -1; git branch --list '*-4-*')"
  printf '#!/bin/sh\nexit 1\n' > .git/hooks/reference-transaction
  chmod +x .git/hooks/reference-transaction
  check "a hook that refuses the branch gives it back too" "lifecycle-sessions: nothing was created, and number 4 is free again
rc=2" "$(run new refused | grep '^lifecycle.*nothing\|^rc')"
  mv .git/hooks/reference-transaction .git/hooks/off
  printf '#!/bin/sh\nexit 1\n' > .git/hooks/post-checkout; chmod +x .git/hooks/post-checkout
  check "a hook that fails after the create does not hide the branch" "lifecycle-sessions: git reported a failure (perhaps a hook), but feature/session-4-hook exists and keeps number 4. Look at it before going on
rc=2
5" "$(run new hook | grep '^lifecycle\|^rc'; run next | head -1)"
  mv .git/hooks/post-checkout .git/hooks/off
  check "from inside a worktree, the next one is not nested" "path: $top/.claude/worktrees/session-5-b" "$(
    at "$top/.claude/worktrees/session-4-hook" sh "$tool" new b | grep '^path')"
  check "a topic git or a path could not take" "lifecycle-sessions: a topic is letters, digits, dots and dashes: 'a/b'
rc=2" "$(run new a/b)"
  check "no topic" "lifecycle-sessions: new needs a topic
rc=2" "$(run new)"
}

# No remote, and worktrees elsewhere under another name.
local_only() {
  repo=$tmp/local; g init "$repo"; cd "$repo" || exit 2
  mkdir .claude
  printf 'remote: none\nintegration_ref: main\nlocal_main: main\nbranch_pattern: "feature/session-{n}-{topic}"\r\nworktree_dir: ../wt   # outside\nworktree_pattern: "s{n}-{topic}"\norphan_branch_globs: ["feature/session-*"]\n' > .claude/lifecycle-manifest.md
  g add -A; g commit -m start
  check "no remote, an outside folder, a carriage return" "session: 1
branch: feature/session-1-x
rc=0" "$(run new x | grep '^session\|^branch: \|^rc')"
  check "its worktree is live, not a leftover" "new	feature/session-1-x	no commits yet, opened 0 hours ago
rc=0" "$(run list | cut -f1,2,4)"
  sed 's/session-{n}-{topic}/{area}-{n}/' .claude/lifecycle-manifest.md > "$tmp/m"
  cp "$tmp/m" .claude/lifecycle-manifest.md
  check "a pattern it cannot fill" "lifecycle-sessions: only {n} and {topic} can be filled in: 'feature/{area}-{n}'
rc=2" "$(run new x)"
  g init "$tmp/bare"
  check "outside the kit" "lifecycle-sessions: no .claude/lifecycle-manifest.md in $(cd "$tmp/bare" && git rev-parse --show-toplevel)
rc=2" "$(at "$tmp/bare" sh "$tool" list)"
}

sweep() {
  fresh sweep
  W=$top/.claude/worktrees
  tree() { g worktree add ".claude/worktrees/$1" -b "feature/session-$1" origin/main; }
  ago 100
  for t in 21-merged 22-scratch 23-ahead 24-dirty 25-idle 28-late; do tree "$t"; done
  for t in 21-merged 22-scratch 28-late; do
    (cd ".claude/worktrees/$t" && work "$t") || exit 2
    g merge --no-ff "feature/session-$t" -m "Merge feature/session-$t"
  done
  g push origin main
  (cd .claude/worktrees/23-ahead && work ahead) || exit 2
  mkdir .claude/worktrees/22-scratch/build; echo x > .claude/worktrees/22-scratch/build/out
  echo x > .claude/worktrees/24-dirty/note.txt; echo x > .claude/worktrees/28-late/note.txt
  ago 5; tree 26-new; tree 27-locked; g worktree lock .claude/worktrees/27-locked
  g worktree add --detach .claude/worktrees/detached feature/session-21-merged
  g branch feature/session-31-merged feature/session-21-merged
  g branch worktree-agent-32 feature/session-23-ahead
  g branch unrelated feature/session-23-ahead
  mkdir .claude/worktrees/40-empty .claude/worktrees/41-full; echo x > .claude/worktrees/41-full/x
  tree 29-gone; mv .claude/worktrees/29-gone "$tmp/moved-away"
  want="safe	feature/session-21-merged	$W/21-merged	merged
safe	feature/session-22-scratch	$W/22-scratch	merged; 1 scratch files, so removing it needs --force
unique-work	feature/session-23-ahead	$W/23-ahead	1 not in origin/main, last 4 days ago
dirty-real	feature/session-24-dirty	$W/24-dirty	1 uncommitted
idle	feature/session-25-idle	$W/25-idle	no commits, opened 4 days ago
new	feature/session-26-new	$W/26-new	no commits yet, opened 5 hours ago
locked	feature/session-27-locked	$W/27-locked	locked; git worktree unlock frees it
dirty-real	feature/session-28-late	$W/28-late	1 uncommitted
gone	feature/session-29-gone	$W/29-gone	its folder is missing; git worktree prune clears it
safe	(detached)	$W/detached	merged
safe	feature/session-31-merged	-	nothing origin/main lacks
unique-work	worktree-agent-32	-	1 not in origin/main, last 4 days ago
leftover	-	$W/40-empty	empty
leftover	-	$W/41-full	not empty
rc=0"
  check "every class" "$(printf '%s\n' "$want" | sort)" "$(run list | sort)"
  g remote set-url origin "$tmp/nowhere"
  got=$(at "$W/21-merged" sh "$tool" list)
  check "its own worktree is never offered" "current	feature/session-21-merged" "$(printf '%s\n' "$got" | grep '21-merged	' | cut -f1,2)"
  check "offline, it says so" "lifecycle-sessions: could not fetch origin, so this is only as fresh as the last fetch" "$(printf '%s\n' "$got" | head -1)"
}

groups=${*:-numbers contention failures local_only sweep}
for group in $groups; do
  (n=0; "$group"; : > "$tmp/done.$group") &
done
wait
n=0
for group in $groups; do
  [ -e "$tmp/done.$group" ] || { echo "FAIL the $group group stopped before its end"; n=$((n + 1)); }
done
n=$((n + $(cat "$tmp"/result.* | grep -c '^pass$\|^FAIL ')))
pass=$(cat "$tmp"/result.* | grep -c '^pass$')
cat "$tmp"/result.* | grep -v '^pass$'
printf '%d passed, %d failed\n' "$pass" "$((n - pass))"
[ "$pass" -eq "$n" ]
