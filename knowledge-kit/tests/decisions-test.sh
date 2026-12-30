#!/bin/sh
# Cases for bin/knowledge-decisions.sh. Builds scratch repositories in a temp
# folder and deletes them. Run from anywhere:
#   sh knowledge-kit/tests/decisions-test.sh
# Prints each failure and a count, and exits 1 if any case failed.

tool=$(unset CDPATH; cd -- "$(dirname -- "$0")/../bin" && pwd)/knowledge-decisions.sh
tmp=$(mktemp -d) || exit 2
trap 'rm -rf "${tmp:?}"' EXIT
n=0
export GIT_CONFIG_COUNT=3 GIT_CONFIG_KEY_0=user.name GIT_CONFIG_VALUE_0=t \
  GIT_CONFIG_KEY_1=user.email GIT_CONFIG_VALUE_1=t@example.com \
  GIT_CONFIG_KEY_2=core.autocrlf GIT_CONFIG_VALUE_2=false
g() { git "$@" >/dev/null 2>&1 || { echo "setup failed: git $*"; exit 2; }; }
# GNU date, then BSD date.
ago() { date -d "$1 days ago" +%Y-%m-%d 2>/dev/null || date -v "-$1d" +%Y-%m-%d; }
put() { printf '# %s\n\n- status: %s\n- date: %s\n%s\nWhy it is so.\n' "$2" "$3" "$(ago "$4")" "${5:-}" > "docs/decisions/$1.md"; }

check() {                                # check <case> <wanted output> <command...>
  n=$((n+1)); what=$1 want=$2 out=$tmp/result.$n; shift 2
  { got=$("$@" 2>&1; echo "rc=$?")
    if [ "$got" = "$want" ]; then echo pass > "$out"
    else printf 'FAIL %s\n--- got\n%s\n--- want\n%s\n' "$what" "$got" "$want" > "$out"; fi; } &
}
at() { cd "$1" || exit 2; shift; "$@"; }
line() { printf '%s\t%s\t%s\t%s' "$@"; }
only() { sh "$tool" list 2>/dev/null | grep "^$1"; }             # only <id>: its row
sorted_check() { sh "$tool" check > ../bad.out; rc=$?; LC_ALL=C sort ../bad.out; return $rc; }

g init -b main "$tmp/repo"; cd "$tmp/repo" || exit 2
mkdir -p .claude docs/decisions
printf 'product_name: x\ndecisions: docs/decisions/   # one file each\n' > .claude/lifecycle-manifest.md
echo '# About this folder' > docs/decisions/README.md
put s1-engine "Use engine A" decided 400
put s3-engine-b "Use engine B" decided 30 "- replaces: s1-engine
"
put s2-colour "Which colour for the door?" open 40
put s4-size "Doors are two metres" proposed 5
put s4-sound "No door sounds" rejected 9
printf '# With CRLF\r\n\r\n- status: decided\r\n- date: %s\r\n\r\n- status: open\r\n' "$(ago 0)" > docs/decisions/s5-crlf.md
g add -A; g commit -m x
cp -R "$tmp/repo" "$tmp/more"; cp -R "$tmp/repo" "$tmp/bad"; cp -R "$tmp/repo" "$tmp/off"; cp -R "$tmp/repo" "$tmp/empty"

open=$(line s2-colour open 40 "Which colour for the door?")
size=$(line s4-size proposed 5 "Doors are two metres")
crlf=$(line s5-crlf decided 0 "With CRLF")
b=$(line s3-engine-b decided 30 "Use engine B")
sound=$(line s4-sound rejected 9 "No door sounds")
a=$(line s1-engine "replaced by s3-engine-b" 400 "Use engine A")
check "waiting first, then settled, and the replaced one says by what" "$open
$size
$crlf
$b
$sound
$a
6 decisions, 2 waiting
rc=0" sh "$tool" list
check "only what waits, from a ref" "$open
$size
2 decisions, 2 waiting
rc=0" sh "$tool" list open proposed --ref main
check "a clean set of files" "rc=0" sh "$tool" check
check "an unknown ref" "knowledge-decisions: no such ref: nope
rc=2" sh "$tool" list --ref nope
check "an unknown status" "knowledge-decisions: not a status or an option: closed
rc=2" sh "$tool" list closed

# A proposal to replace a decision leaves it standing until it is decided.
(cd "$tmp/more" && put s6-engine-c "Use engine C" proposed 1 "- replaces: s3-engine-b
")
check "an untracked file counts, and a proposal replaces nothing yet" "$open
$size
$(line s6-engine-c proposed 1 "Use engine C")
$crlf
$b
$sound
$a
7 decisions, 3 waiting
rc=0" at "$tmp/more" sh "$tool" list

(cd "$tmp/bad" && mkdir docs/decisions/deep && put deep/s7-x X open 1 && put Bad_Name X open 1 &&
  printf 'no title\n- status: maybe\n- date: 2026-13-01\n- replaces: s8-bad, s9-gone\n' > docs/decisions/s8-bad.md)
check "every kind of bad file" "docs/decisions/Bad_Name.md: is not named s<N>-<slug>.md in lower case, directly in docs/decisions
docs/decisions/deep/s7-x.md: is not named s<N>-<slug>.md in lower case, directly in docs/decisions
docs/decisions/s8-bad.md: has no \"# title\" on its first line
docs/decisions/s8-bad.md: needs \"- date:\" as YYYY-MM-DD
docs/decisions/s8-bad.md: needs \"- status:\" open, proposed, decided or rejected
docs/decisions/s8-bad.md: replaces itself
docs/decisions/s8-bad.md: replaces s9-gone, which is not here
rc=1" at "$tmp/bad" sorted_check
check "a file with no usable status is listed, not hidden" "$(line s8-bad maybe '?' '')
rc=0" at "$tmp/bad" only s8-bad

(cd "$tmp/empty" && git rm -rq docs/decisions && git commit -qm empty) || exit 2
check "no decisions yet" "0 decisions, 0 waiting
rc=0" at "$tmp/empty" sh "$tool" list
echo 'decisions: none' > "$tmp/off/.claude/lifecycle-manifest.md"
check "turned off" "knowledge-decisions: decisions is not set in the manifest
rc=2" at "$tmp/off" sh "$tool" list

wait
pass=$(cat "$tmp"/result.* | grep -c '^pass$')
cat "$tmp"/result.* | grep -v '^pass$'
printf '%d passed, %d failed\n' "$pass" "$((n - pass))"
[ "$pass" -eq "$n" ]
