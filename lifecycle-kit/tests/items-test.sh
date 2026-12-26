#!/bin/sh
# Cases for bin/lifecycle-items.sh. Builds a scratch repository in a temp folder
# and deletes it. Run from anywhere:
#   sh lifecycle-kit/tests/items-test.sh
# Prints each failure and a count, and exits 1 if any case failed.

tool=$(unset CDPATH; cd -- "$(dirname -- "$0")/../bin" && pwd)/lifecycle-items.sh
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT
n=0
repo="$tmp/repo"
mkdir -p "$repo/.claude" "$repo/work/art" "$repo/work/tool"
cd "$repo" || exit 2
g() { git -c user.name=t -c user.email=t@example.com -c core.hooksPath=/dev/null -c core.autocrlf=false "$@" >/dev/null 2>&1; }
now=$(date +%s)
commit() {                               # commit <days ago>
  GIT_COMMITTER_DATE="$((now - $1 * 86400 - 60)) +0000"; export GIT_COMMITTER_DATE
  if ! { g add -A && g commit -m x; }; then echo "setup failed"; exit 2; fi
}
item() { printf '# %s\n\n- done_when: it works\n%s' "$2" "${3:-}" > "work/$1.md"; }

g init -b main
printf 'remote: origin\nintegration_ref: main   # local\nbranch_pattern: "feature/session-{n}-{topic}"\nwork_items: work/\n' > .claude/lifecycle-manifest.md
echo 'About this folder' > work/README.md
item art/s1-old "The oldest" ; commit 9
item tool/s2-gate "A gate" ; item s3-flat "No thread" "- after: s2-gate, s99-gone
" ; commit 5
printf '# With CRLF\r\n\r\n- done_when: x\r\n- rank: 2\r\n' > work/art/s4-crlf.md
item tool/s5-top "Ranked first" "- rank: 1

- rank: 7
- after: s2-gate
" ; commit 2
g worktree add "$tmp/wt" -b feature/session-6-tool-gate      # new, no commits yet
g branch feature/session-7-art-crlf                          # merged leftover: not live
g switch -c feature/session-8-art-old; echo x > x; commit 0; g switch main
mkdir "$tmp/bare" && (cd "$tmp/bare" && g init -b main)
cp -R "$repo" "$tmp/bad" && cp -R "$repo" "$tmp/moved" && cp -R "$repo" "$tmp/off"

check() {                                # check <case> <wanted output> <command...>
  n=$((n+1)); what=$1 want=$2 out=$tmp/result.$n; shift 2
  { got=$("$@" 2>&1; echo "rc=$?")
    if [ "$got" = "$want" ]; then echo pass > "$out"
    else printf 'FAIL %s\n--- got\n%s\n--- want\n%s\n' "$what" "$got" "$want" > "$out"; fi; } &
}
at() { cd "$1" || exit 2; shift; "$@"; }
line() { printf '%s\t%s\t%s\t%s\t%s' "$@"; }
top=$(line s5-top tool-top ready 2 "Ranked first")
crlf=$(line s4-crlf art-crlf ready 2 "With CRLF")
old=$(line s1-old art-old "taken by feature/session-8-art-old" 9 "The oldest")
gate=$(line s2-gate tool-gate "taken by feature/session-6-tool-gate" 5 "A gate")
flat=$(line s3-flat flat "waits on s2-gate" 5 "No thread")

check "every item, ranked first and then oldest" "$top
$crlf
$old
$gate
$flat
5 items, 2 ready, oldest 9 days
rc=0" sh "$tool" list
check "the same from a ref" "$top
$crlf
$old
$gate
$flat
5 items, 2 ready, oldest 9 days
rc=0" sh "$tool" list --ref main
check "one thread" "$crlf
$old
2 items, 1 ready, oldest 9 days
rc=0" sh "$tool" list art
check "the first ready item" "$top
rc=0" sh "$tool" next
check "the first ready item of a thread" "$crlf
rc=0" sh "$tool" next art
check "nothing ready" "rc=1" sh "$tool" next story
check "a ref from before the ranked items" "rc=1" sh "$tool" next --ref main~1
check "an unknown ref" "lifecycle-items: no such ref: nope
rc=2" sh "$tool" list --ref nope
check "a clean set of files" "rc=0" sh "$tool" check
check "a repository without the kit" "lifecycle-items: no .claude/lifecycle-manifest.md in $(cd "$tmp/bare" && git rev-parse --show-toplevel)
rc=2" at "$tmp/bare" sh "$tool" list

# An item moved between threads keeps its age; one not yet committed is new.
(cd "$tmp/moved" && git mv work/art/s1-old.md work/tool/s1-old.md && commit 0 && item s9-new "Just written" "- after: s98-gone
")
check "moved, and untracked" "$top
$crlf
$(line s1-old tool-old ready 9 "The oldest")
$gate
$flat
$(line s9-new new ready 0 "Just written")
6 items, 4 ready, oldest 9 days
rc=0" at "$tmp/moved" sh "$tool" list

(cd "$tmp/bad" && mkdir -p work/art/deep && item art/deep/s1-x X && item Bad_Name X &&
  printf 'no title\n- rank: high\n- after: s2-gate, s7-bad\n' > work/s7-bad.md && item s2-gate Twice)
check "every kind of bad file" "work/Bad_Name.md: is not named [<thread>/]s<N>-<slug>.md in lower case
work/art/deep/s1-x.md: is more than one folder deep
work/art/deep/s1-x.md: is not named [<thread>/]s<N>-<slug>.md in lower case
work/s7-bad.md: has no \"# title\" on its first line
work/s7-bad.md: has a rank that is not a whole number
work/s7-bad.md: waits on itself
work/s7-bad.md: has no \"- done_when:\" under its title
work/tool/s2-gate.md: repeats an id used in another thread
rc=1" at "$tmp/bad" sh "$tool" check

echo 'work_items: none' > "$tmp/off/.claude/lifecycle-manifest.md"
check "turned off" "lifecycle-items: work_items is not set in the manifest
rc=2" at "$tmp/off" sh "$tool" next

wait
pass=$(cat "$tmp"/result.* | grep -c '^pass$')
cat "$tmp"/result.* | grep -v '^pass$'
printf '%d passed, %d failed\n' "$pass" "$((n - pass))"
[ "$pass" -eq "$n" ]
