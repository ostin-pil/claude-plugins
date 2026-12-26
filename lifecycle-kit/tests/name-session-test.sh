#!/bin/sh
# Cases for hooks/name-session.sh. Builds a scratch repository, worktrees and fake
# transcripts in a temp folder and deletes it. Run from anywhere:
#   sh lifecycle-kit/tests/name-session-test.sh
# Prints each failure and a count, and exits 1 if any case failed.

hook=$(unset CDPATH; cd -- "$(dirname -- "$0")/../hooks" && pwd)/name-session.sh
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT
n=0

repo="$tmp/repo"
wt="$repo/.claude/worktrees"
mkdir -p "$repo/.claude"
manifest() { printf 'x\n%s\ny: z\n' "$1" > "$repo/.claude/lifecycle-manifest.md"; }
manifest 'branch_pattern: "feature/session-{n}-{topic}"   # topic is a word'
g() { git -C "$repo" -c user.name=t -c user.email=t@example.com -c core.hooksPath=/dev/null "$@" >/dev/null 2>&1; }
if ! { g init -b main && g add -A && g commit -m x; }; then echo "setup failed"; exit 2; fi
for b in session-70-search session-7-search session-71-export; do
  g worktree add "$wt/$b" -b "feature/$b" || { echo "setup failed"; exit 2; }
done
mkdir "$wt/session-70-search/deep"

# Transcripts: one where git said it made session 70's branch; one that also asked
# for 71's with the output cut; one that only talked about 70 and offered it.
printf '%s\n' '{"content":"Preparing worktree (new branch '"'"'feature/session-70-search'"'"')\nHEAD is now at abc"}' > "$tmp/t70"
{ cat "$tmp/t70"; printf '%s\n' '{"input":{"command":"cd \"/x y\" && git worktree add w -b feature/session-71-export origin/main | tail -1"}}'; } > "$tmp/t71"
printf '%s\n' '{"content":"see feature/session-70-search"}' \
  '{"description":"git worktree add w -b feature/session-70-search origin/main"}' > "$tmp/offered"
printf '%s\n' '{"input":{"command":"git switch -q -c \"feature/session-70-search\""}}' > "$tmp/quoted"

run() {                                  # run <transcript> <cwd> [<title>]
  t=; [ $# -lt 3 ] || t=",\"session_title\":\"$3\""
  printf '{"transcript_path":"%s","cwd":"%s"%s,"prompt":"a \\"session_title\\":\\"x\\" \\"cwd\\":\\"/y\\""}' \
    "$tmp/$1" "$2" "$t" | sh "$hook"
  echo "rc=$?"
}
# Each case runs in the background and leaves one result file; settle waits for
# them. Call it before changing the manifest or the branch under them.
check() {                                # check <case> <wanted output> <command...>
  n=$((n+1)); what=$1 want=$2 out=$tmp/result.$n; shift 2
  { got=$("$@")
    if [ "$got" = "$want" ]; then echo pass > "$out"
    else printf 'FAIL %s\n  got:  %s\n  want: %s\n' "$what" "$got" "$want" > "$out"; fi; } &
  [ $((n % 8)) -ne 0 ] || wait
}
settle() { wait; }
named() { printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","sessionTitle":"%s"}}\nrc=0' "$1"; }
none="rc=0"
w70="$wt/session-70-search" w71="$wt/session-71-export"

check "named for the branch it created" "$(named session-70-search)" run t70 "$w70"
check "from a folder inside the worktree" "$(named session-70-search)" run t70 "$w70/deep"
check "from a command whose output was cut" "$(named session-71-export)" run t71 "$w71"
check "from a quoted branch name" "$(named session-70-search)" run quoted "$w70"
check "already named" "$none" run t70 "$w70" session-70-search
check "a second branch is added" "$(named 'session-70-search + 71-export')" run t71 "$w71" session-70-search
check "and only once" "$none" run t71 "$w70" 'session-70-search + 71-export'
check "a name the user gave stays" "$none" run t70 "$w70" my-own-name
check "a branch only mentioned or offered" "$none" run offered "$w70"
check "a branch it did not create, however alike" "$none" run t70 "$wt/session-7-search"
check "the primary checkout on main" "$none" run t70 "$repo"
check "a missing transcript" "$none" run gone "$w70"
check "a folder that is gone" "$none" run t70 "$tmp/nowhere"
check "outside any repository" "$none" run t70 "$tmp"
empty() { sh "$hook" < /dev/null; echo "rc=$?"; }
check "empty input" "$none" empty

# Windows sends the cwd with escaped backslashes.
if command -v cygpath >/dev/null 2>&1; then
  win=$(cygpath -w "$w70" | sed 's/\\/\\\\/g')
  check "a Windows cwd" "$(named session-70-search)" run t70 "$win"
fi

# The branch-only form, in the primary checkout, under other patterns.
settle
g switch -c work/12-parser
printf '%s\n' '{"content":"Switched to a new branch '"'"'work/12-parser'"'"'"}' > "$tmp/t12"
check "a branch outside the pattern" "$none" run t12 "$repo"
settle
manifest 'branch_pattern: work/{n}-{topic}  # unquoted'
check "a project's own pattern, branch-only" "$(named 12-parser)" run t12 "$repo"
settle
manifest 'branch_pattern: "work/{topic}"'
check "a pattern with no number" "$none" run t12 "$repo"
settle
rm "$repo/.claude/lifecycle-manifest.md"
check "a project without the kit" "$none" run t12 "$repo"

settle
pass=$(cat "$tmp"/result.* | grep -c '^pass$')
cat "$tmp"/result.* | grep -v '^pass$'
printf '%d passed, %d failed\n' "$pass" "$((n - pass))"
[ "$pass" -eq "$n" ]
