#!/bin/sh
# The project's decisions: what was settled, and what still waits for an answer.
#
#   knowledge-decisions.sh list [<status>...] [--ref <ref>]   one line each
#   knowledge-decisions.sh check                              the files' format
#
# Decisions live in the manifest's decisions directory, one file each, named
# s<N>-<slug>.md after the session that wrote it. skills/decisions/SKILL.md defines
# the format. A file each, because parallel sessions then never edit the same page or
# race for the same number.
#
# list prints tab-separated lines: id, status, days since its date, title, and a
# count on stderr. The statuses are open, proposed, decided and rejected, plus
# replaced, which no file says about itself: it is what a decision becomes when a
# later decided one names it in "replaces". Waiting ones come first, oldest first,
# then the settled ones, newest first. Without --ref it reads the working tree,
# untracked files included.
#
# Read-only, and dependency-free on purpose: sh + git + awk + sort. The files are
# read in one git call, because a process per file is slow on Windows.

die() { echo "knowledge-decisions: $*" >&2; exit 2; }

cmd=${1:-} want='' ref=''
[ $# -eq 0 ] || shift
while [ $# -gt 0 ]; do
  case $1 in
    --ref) [ $# -ge 2 ] || die "--ref needs a value"; ref=$2; shift 2 ;;
    open|proposed|decided|rejected|replaced) want="$want $1"; shift ;;
    *) die "not a status or an option: $1" ;;
  esac
done
case $cmd in list|check) ;; *) die "usage: list [<status>...] [--ref <ref>], or check" ;; esac

top=$(git rev-parse --show-toplevel 2>/dev/null) || die "not in a git repository"
cd "$top" || exit 2
[ -f .claude/lifecycle-manifest.md ] || die "no .claude/lifecycle-manifest.md in $top"

# The value may be quoted, and may carry a comment or a carriage return.
dir=''
while IFS= read -r line || [ -n "$line" ]; do
  case $line in decisions:*) dir=${line#decisions:}; break ;; esac
done < .claude/lifecycle-manifest.md
dir=${dir#"${dir%%[![:space:]]*}"}
case $dir in
  \"*) dir=${dir#\"}; dir=${dir%%\"*} ;;
  *) dir=${dir%%[[:space:]]*} ;;
esac
dir=${dir%/}
case $dir in ''|none) die "decisions is not set in the manifest" ;; esac
[ -z "$ref" ] || git rev-parse -q --verify "$ref^{commit}" >/dev/null || die "no such ref: $ref"

untracked=--untracked
[ -z "$ref" ] || untracked=''
{
  # Exit 1 is no match; anything above is a failure, and must not read as "none".
  git grep --no-color --heading -n ${untracked:+"$untracked"} -E '^' ${ref:+"$ref"} -- "$dir/*.md"
  [ $? -le 1 ] || echo '=failed'
} | CMD=$cmd DIR=$dir REF=$ref WANT="$want " TODAY=$(date +%Y-%m-%d) awk '
  # Days since 1970-01-01, or "" for something that is not a date.
  function days(d,   y, m, k) {
    if (d !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) return ""
    y = substr(d, 1, 4) + 0; m = substr(d, 6, 2) + 0; k = substr(d, 9, 2) + 0
    if (m < 1 || m > 12 || k < 1 || k > 31) return ""
    if (m <= 2) { y--; m += 12 }
    return 365 * y + int(y / 4) - int(y / 100) + int(y / 400) + int((153 * (m - 3) + 2) / 5) + k - 719469
  }
  function say(what) { print dir name[i] ".md: " what; bad = 1 }
  BEGIN { dir = ENVIRON["DIR"] "/"; prefix = ENVIRON["REF"] == "" ? "" : ENVIRON["REF"] ":" }
  { sub(/\r$/, "") }
  $0 == "=failed" { failed = 1; exit }
  !/^[0-9]+:/ {
    p = substr($0, length(prefix) + 1)
    if (index(p, dir) != 1) next
    p = substr(p, length(dir) + 1); sub(/\.md$/, "", p)
    skip = p == "README"
    if (!skip) name[++n] = p
    fields = closed = 0
    next
  }
  skip || closed { next }
  # The fields are the "- key: value" lines under the title, up to a blank line.
  {
    row = $0 + 0; text = substr($0, index($0, ":") + 1)
    if (row == 1) { if (text ~ /^# ./) title[n] = substr(text, 3) }
    else if (text ~ /^[ \t]*$/) closed = fields
    else if (match(text, /^- (status|date|replaces): */)) {
      fields = 1; key = text; sub(/^- /, "", key); sub(/:.*/, "", key)
      v = substr(text, RLENGTH + 1); sub(/[ \t]+$/, "", v); value[n, key] = v
    } else if (text ~ /^- [a-z_]+:/) fields = 1
  }
  END {
    if (failed) { print "=failed"; exit }
    for (i = 1; i <= n; i++) known[name[i]] = 1
    if (ENVIRON["CMD"] == "check") {
      for (i = 1; i <= n; i++) {
        if (name[i] !~ /^s[0-9]+-[a-z0-9]+(-[a-z0-9]+)*$/) say("is not named s<N>-<slug>.md in lower case, directly in " ENVIRON["DIR"])
        if (title[i] == "") say("has no \"# title\" on its first line")
        if (value[i, "status"] !~ /^(open|proposed|decided|rejected)$/) say("needs \"- status:\" open, proposed, decided or rejected")
        if (days(value[i, "date"]) == "") say("needs \"- date:\" as YYYY-MM-DD")
        m = split(value[i, "replaces"], r, /[ ,]+/)
        for (j = 1; j <= m; j++) if (r[j] == name[i]) say("replaces itself")
          else if (r[j] != "" && !(r[j] in known)) say("replaces " r[j] ", which is not here")
      }
      if (bad) print "=bad"
      exit
    }
    for (i = 1; i <= n; i++) if (value[i, "status"] == "decided") {
      m = split(value[i, "replaces"], r, /[ ,]+/)
      for (j = 1; j <= m; j++) if (r[j] != "") by[r[j]] = name[i]
    }
    now = days(ENVIRON["TODAY"])
    split("open proposed decided rejected replaced", order, " ")
    for (j in order) rank[order[j]] = j
    for (i = 1; i <= n; i++) {
      s = name[i] in by ? "replaced" : value[i, "status"]
      if (ENVIRON["WANT"] != " " && index(ENVIRON["WANT"], " " s " ") == 0) continue
      d = days(value[i, "date"]); age = d == "" ? "?" : now - d
      # A file without a usable status or date is shown first, not hidden.
      at = s in rank ? rank[s] : 0; waits = at <= 2
      gsub(/\t/, " ", title[i])
      printf "%d\t%09d\t%s\t%s\t%s\t%s\n", waits ? 0 : at, waits ? 500000 - age : 500000 + age, name[i],
        s == "replaced" ? "replaced by " by[name[i]] : (s == "" ? "no status" : s), age, title[i]
    }
  }' | sort | CMD=$cmd awk '
  $0 == "=failed" { failed = 1; exit }
  $0 == "=bad" { bad = 1; next }
  ENVIRON["CMD"] == "check" { print; next }
  { n++; split($0, f, "\t"); if (f[1] == 0) waiting++; sub(/^[^\t]*\t[^\t]*\t/, ""); print }
  END {
    if (failed) { print "knowledge-decisions: could not read the files" | "cat 1>&2"; exit 2 }
    if (ENVIRON["CMD"] == "list") printf "%d decisions, %d waiting\n", n, waiting | "cat 1>&2"
    exit bad
  }'
