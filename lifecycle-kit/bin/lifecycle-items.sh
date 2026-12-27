#!/bin/sh
# The project's work items: what is waiting to be built, one file per item.
#
#   lifecycle-items.sh list [<thread>] [--ref <ref>]   every item, in order
#   lifecycle-items.sh next [<thread>] [--ref <ref>]   the first ready item
#   lifecycle-items.sh check                           the files' format
#
# Items live under the manifest's work_items directory, as s<N>-<slug>.md, or
# <thread>/s<N>-<slug>.md in a project that works in threads. <N> is the session
# that filed it. The template's "Work items" section defines the format.
#
# list and next print tab-separated lines: id, topic, status, age in days,
# title. list adds a count on stderr. next exits 1 when nothing is ready.
# Without --ref they read the working tree, untracked files included.
#
# Order: ranked items first, lowest rank first, then the oldest.
#
# Nothing records a claim. An item's topic is its slug, after its thread if it has
# one (art/s10-look-gate.md is art-look-gate), and it is taken while a live
# session branch carries that topic. Live means checked out in a worktree, or
# holding commits the integration ref lacks. So creating the branch takes the
# item, and merging or deleting the branch gives it back.
#
# Read-only, and dependency-free on purpose: sh + git + awk + sort. Each question
# is one git call over every item, because a process per file is slow on Windows.

die() { echo "lifecycle-items: $*" >&2; exit 2; }

cmd=${1:-} thread='' ref=''
[ $# -eq 0 ] || shift
while [ $# -gt 0 ]; do
  case $1 in
    --ref) [ $# -ge 2 ] || die "--ref needs a value"; ref=$2; shift 2 ;;
    -*) die "unknown option $1" ;;
    *) thread=$1; shift ;;
  esac
done
case $cmd in list|next|check) ;; *) die "usage: list|next [<thread>] [--ref <ref>], or check" ;; esac

top=$(git rev-parse --show-toplevel 2>/dev/null) || die "not in a git repository"
cd "$top" || exit 2
[ -f .claude/lifecycle-manifest.md ] || die "no .claude/lifecycle-manifest.md in $top"

# Manifest values may be quoted, and may carry a comment or a carriage return.
value() {
  v=${1#*:}
  v=${v#"${v%%[![:space:]]*}"}
  case $v in
    \"*) v=${v#\"}; v=${v%%\"*} ;;
    *) v=${v%%[[:space:]]*} ;;
  esac
}
items='' pattern='' base='' remote=''
while IFS= read -r line || [ -n "$line" ]; do
  case $line in
    work_items:*) value "$line"; items=${v%/} ;;
    branch_pattern:*) value "$line"; pattern=$v ;;
    integration_ref:*) value "$line"; base=$v ;;
    remote:*) value "$line"; remote=$v ;;
  esac
done < .claude/lifecycle-manifest.md
case $items in ''|none) die "work_items is not set in the manifest" ;; esac

if [ "$cmd" = check ]; then
  git ls-files -co --exclude-standard -- "$items" | sort -u | {
    bad=0 ids=' '
    say() { echo "$f: $1"; bad=1; }
    while IFS= read -r f; do
      [ -f "$f" ] || continue
      rel=${f#"$items"/} name=${f##*/}
      [ "$rel" != README.md ] || continue
      case $rel in */*/*) say "is more than one folder deep" ;; esac
      printf '%s\n' "$rel" | grep -qE '^([a-z0-9]+/)?s[0-9]+-[a-z0-9]+(-[a-z0-9]+)*\.md$' ||
        say "is not named [<thread>/]s<N>-<slug>.md in lower case"
      case $ids in *" $name "*) say "repeats an id used in another thread" ;; esac
      ids="$ids$name "
      problems=$(awk -v self="${name%.md}" '
        { sub(/\r$/, "") }
        NR == 1 && !/^# ./ { print "has no \"# title\" on its first line" }
        fields && /^[ \t]*$/ { exit }
        /^- [a-z_]+:/ { fields = 1 }
        /^- done_when: *[^ ]/ { done = 1 }
        /^- rank:/ && !/^- rank: *[0-9]+ *$/ { print "has a rank that is not a whole number" }
        /^- after:/ && index($0 ",", " " self ",") { print "waits on itself" }
        END { if (!done) print "has no \"- done_when:\" under its title" }' "$f")
      [ -z "$problems" ] || { printf '%s\n' "$problems" | sed "s|^|$f: |"; bad=1; }
    done
    exit $bad
  }
  exit
fi

[ -z "$ref" ] || git rev-parse -q --verify "$ref^{commit}" >/dev/null || die "no such ref: $ref"
git rev-parse -q --verify "$base^{commit}" >/dev/null 2>&1 || base=''
untracked=--untracked
[ -z "$ref" ] || untracked=''

{
  echo '=live'
  git worktree list --porcelain | sed -n 's/^branch //p'
  git for-each-ref ${base:+"--no-merged=$base"} --format='%(refname)' refs/heads "refs/remotes/${remote:-origin}"
  echo '=added'
  git log --no-renames --diff-filter=A --name-only --format='tformat:=at %ct' ${ref:+"$ref"} -- "$items" 2>/dev/null
  echo '=items'
  # Exit 1 is no match; anything above is a failure, and must not read as "none".
  git grep --no-color --heading -n ${untracked:+"$untracked"} -E '^(# |- [a-z_]+:|[[:space:]]*$)' ${ref:+"$ref"} -- "$items"
  [ $? -le 1 ] || echo '=failed'
} | BEFORE=${pattern%%'{n}'*} AFTER=${pattern#*'{n}'} DIR=$items REF=$ref \
    REMOTE=${remote:-origin} THREAD=$thread NOW=$(date +%s) awk '
  BEGIN {
    before = ENVIRON["BEFORE"]; sep = ENVIRON["AFTER"]; sub(/[{].*/, "", sep)
    dir = ENVIRON["DIR"] "/"; prefix = ENVIRON["REF"] == "" ? "" : ENVIRON["REF"] ":"
    remote = "refs/remotes/" ENVIRON["REMOTE"] "/"
  }
  # The id a path names, or "" for a file that is not an item. Sets thread.
  function item(p) {
    if (index(p, dir) != 1) return ""
    p = substr(p, length(dir) + 1); thread = ""
    if (p ~ /^[a-z0-9]+\//) { thread = p; sub(/\/.*/, "", thread); p = substr(p, length(thread) + 2) }
    if (p !~ /^s[0-9]+-[a-z0-9-]+\.md$/) return ""
    return substr(p, 1, length(p) - 3)
  }
  { sub(/\r$/, "") }
  $0 == "=failed" { failed = 1; exit }
  $0 == "=live" || $0 == "=added" || $0 == "=items" { part = $0; next }
  part == "=live" {
    if (index($0, "refs/heads/") == 1) b = substr($0, 12)
    else if (index($0, remote) == 1) b = substr($0, length(remote) + 1)
    else next
    if (b in seen || index(b, before) != 1) next
    seen[b] = 1
    t = substr(b, length(before) + 1)
    if (!match(t, /^[0-9]+/)) next
    t = substr(t, RLENGTH + 1)
    if (index(t, sep) != 1) next
    t = substr(t, length(sep) + 1)
    held[t] = held[t] (held[t] == "" ? "" : ", ") b
    next
  }
  # The log runs newest first, so the last date seen is the first add. Keyed by
  # id, so moving an item to another thread keeps its age.
  part == "=added" {
    if ($1 == "=at") at = $2
    else { id = item($0); if (id != "") added[id] = at }
    next
  }
  !/^[0-9]+:/ {
    id = item(substr($0, length(prefix) + 1))
    if (id != "") { n++; ids[n] = id; of[id] = thread }
    fields = closed = 0
    next
  }
  # The fields are the "- key: value" lines under the title, up to a blank line.
  id == "" || closed { next }
  {
    row = $0 + 0; text = substr($0, index($0, ":") + 1)
    if (text ~ /^- /) fields = 1
    if (row == 1) title[id] = substr(text, 3)
    else if (text ~ /^[ \t]*$/) closed = fields
    else if (text ~ /^- rank: *[0-9]+ *$/) rank[id] = substr(text, 8) + 0
    else if (text ~ /^- after:/) after[id] = substr(text, 9)
  }
  END {
    if (failed) { print "=failed"; exit }
    now = ENVIRON["NOW"]
    for (i = 1; i <= n; i++) {
      id = ids[i]
      if (ENVIRON["THREAD"] != "" && of[id] != ENVIRON["THREAD"]) continue
      topic = id; sub(/^s[0-9]+-/, "", topic)
      if (of[id] != "") topic = of[id] "-" topic
      waits = ""
      m = split(after[id], w, /[ ,]+/)
      for (j = 1; j <= m; j++) if (w[j] != "" && w[j] in of) waits = waits (waits == "" ? "" : ", ") w[j]
      status = "ready"
      if (topic in held) status = "taken by " held[topic]
      else if (waits != "") status = "waits on " waits
      when = id in added ? added[id] : now
      gsub(/\t/, " ", title[id])
      printf "%09d\t%012d\t%s\t%s\t%s\t%d\t%s\n", (id in rank ? rank[id] : 999999999), when, id, topic, status, (now - when) / 86400, title[id]
    }
  }' | sort | CMD=$cmd awk -F '\t' '
  $0 == "=failed" { failed = 1; exit 2 }
  { row = $0; sub(/^[^\t]*\t[^\t]*\t/, "", row); n++; if ($6 > oldest) oldest = $6 }
  ENVIRON["CMD"] == "list" { print row }
  $5 == "ready" { ready++; if (ready == 1 && ENVIRON["CMD"] == "next") print row }
  END {
    if (failed) exit 2
    if (ENVIRON["CMD"] == "list") printf "%d items, %d ready, oldest %d days\n", n, ready, oldest | "cat 1>&2"
    else exit !ready
  }'
