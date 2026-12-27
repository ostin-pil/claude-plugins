#!/bin/sh
# The project's sessions: the number the next one takes, and which of the open
# ones can go.
#
#   lifecycle-sessions.sh next                    the next number; takes nothing
#   lifecycle-sessions.sh new <topic> [--branch]  take a number and open a session
#   lifecycle-sessions.sh list                    the other worktrees and branches
#
# new opens the session in a new worktree, or with --branch by switching this
# checkout, always off the freshly fetched integration ref.
#
# Why a number is taken and not just read: git refuses a branch only when its
# whole name exists, so two sessions with different topics could both become
# session 24. Here the number is a directory in the common git dir, which every
# worktree of the clone shares. mkdir makes it or fails, with nothing in between,
# so only one session gets it. A number is never given back once its branch
# exists. Another clone is seen only through what it has pushed.
#
# list prints tab-separated lines: class, branch, path, note. The classes:
#   safe         its work was merged, and nothing in it is uncommitted
#   new          no commits yet, opened under two days ago: maybe a live session
#   idle         no commits yet, and older than that
#   unique-work  commits the integration ref lacks
#   dirty-real   nothing to merge, but uncommitted changes
#   locked       locked with git worktree lock
#   current      the worktree this was run from
#   gone         registered, but its folder is missing
#   leftover     a folder no worktree owns
#
# "Merged" and "not started" look the same to a commit count: both have nothing
# the integration ref lacks. The difference is where the tip sits. A merge commit
# puts the merged tip on its second parent, while a branch that never had a commit
# still points at the integration branch's own line. A branch that landed by
# fast-forward therefore reads as not started, which errs towards keeping it.
#
# Dependency-free on purpose: sh + git + awk + grep + sed. Few processes, because
# each one is slow to start on Windows.

die() { echo "lifecycle-sessions: $*" >&2; exit 2; }

cmd=${1:-} topic='' mode=worktree
[ $# -eq 0 ] || shift
while [ $# -gt 0 ]; do
  case $1 in
    --branch) mode=branch ;;
    -*) die "unknown option $1" ;;
    *) [ -z "$topic" ] || die "one topic, not two: $topic, $1"; topic=$1 ;;
  esac
  shift
done
case $cmd in next|new|list) ;; *) die "usage: next, new <topic> [--branch], or list" ;; esac

here='' common=''
{ IFS= read -r here; IFS= read -r common; } <<EOF
$(git rev-parse --show-toplevel --path-format=absolute --git-common-dir 2>/dev/null)
EOF
[ -n "$here" ] && [ -n "$common" ] || die "not in a git repository"
cd "$here" || exit 2
[ -f .claude/lifecycle-manifest.md ] || die "no .claude/lifecycle-manifest.md in $here"
worktrees=$(git worktree list --porcelain) || exit 2
IFS= read -r primary <<EOF
$worktrees
EOF
primary=${primary#worktree }
claims=$common/lifecycle/sessions

# Manifest values may be quoted, and may carry a comment or a carriage return.
value() {
  v=${1#*:}
  v=${v#"${v%%[![:space:]]*}"}
  case $v in
    \"*) v=${v#\"}; v=${v%%\"*} ;;
    *) v=${v%%[[:space:]]*} ;;
  esac
}
entries() {                              # an inline list, one entry per line
  v=${1#*\[}
  printf '%s\n' "${v%%\]*}" | tr -d "\"'\r" | tr ',' '\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; /^$/d'
}
remote='' base='' main='' pattern='' trees='' treepattern='' logs='' archive='' logpattern='' globs='' scratch=''
while IFS= read -r line || [ -n "$line" ]; do
  case $line in
    remote:*) value "$line"; remote=$v ;;
    integration_ref:*) value "$line"; base=$v ;;
    local_main:*) value "$line"; main=$v ;;
    branch_pattern:*) value "$line"; pattern=$v ;;
    worktree_dir:*) value "$line"; trees=${v%/} ;;
    worktree_pattern:*) value "$line"; treepattern=$v ;;
    log_dir:*) value "$line"; logs=$v ;;
    log_archive:*) value "$line"; archive=$v ;;
    log_pattern:*) value "$line"; logpattern=$v ;;
    orphan_branch_globs:*) [ "$cmd" != list ] || globs=$(entries "$line") ;;
    scratch_paths:*) [ "$cmd" != list ] || scratch=$(entries "$line") ;;
  esac
done < .claude/lifecycle-manifest.md
trees=${trees:-.claude/worktrees}
case $trees in /*|[A-Za-z]:*) ;; *) trees=$primary/$trees ;; esac

# A project with no remote has nothing to fetch, whatever its manifest calls it.
if git remote | grep -qxF "${remote:-origin}"; then
  git fetch --prune --quiet "${remote:-origin}" 2>/dev/null ||
    echo "lifecycle-sessions: could not fetch ${remote:-origin}, so this is only as fresh as the last fetch" >&2
fi
git rev-parse -q --verify "$base^{commit}" >/dev/null 2>&1 || die "integration_ref '$base' does not resolve"

if [ "$cmd" = list ]; then
  tmp=$(mktemp -d) || exit 2
  trap 'rm -rf "${tmp:?}"' EXIT
  git rev-list --first-parent "$base" > "$tmp/line" || die "could not read the history of $base"
  now=$(date +%s)
  row() { printf '%s\t%s\t%s\t%s\n' "$1" "${branch:-(detached)}" "$path" "$2"; }

  # Sets real and noise: how many changed paths matter, and how many are scratch.
  changes() {
    real=0 noise=0
    git -C "$path" status --porcelain --untracked-files=all > "$tmp/status" 2>/dev/null || return 1
    while IFS= read -r changed; do
      file=${changed#???} file=${file#\"} known=''
      while IFS= read -r s; do
        case $file in "$s"|"${s%/}"/*) [ -z "$s" ] || known=1 ;; esac
      done <<EOF
$scratch
EOF
      if [ -n "$known" ]; then noise=$((noise + 1)); else real=$((real + 1)); fi
    done < "$tmp/status"
  }

  classify() {
    [ -z "$gone" ] || { row gone "its folder is missing; git worktree prune clears it"; return; }
    [ "$path" != "$here" ] || { row current "this was run from it"; return; }
    [ -z "$locked" ] || { row locked "locked; git worktree unlock frees it"; return; }
    ahead=$(git rev-list --count "$base..$head" 2>/dev/null)
    case $ahead in
      0) ;;
      ''|*[!0-9]*) row unique-work "its commits could not be counted"; return ;;
      *) row unique-work "$ahead not in $base, last $(git log -1 --format=%cr "$head")"; return ;;
    esac
    changes || { row dirty-real "its status could not be read"; return; }
    [ "$real" -eq 0 ] || { row dirty-real "$real uncommitted"; return; }
    if grep -qxF "$head" "$tmp/line"; then
      # When HEAD last moved here: the reflog's own clock, not the commit's.
      at=$(git -C "$path" reflog show -1 --date=unix --format=%gd HEAD 2>/dev/null)
      at=${at#*@\{} at=${at%\}}
      case $at in
        ''|*[!0-9]*) row new "no commits yet, age unknown" ;;
        *) if [ $((now - at)) -ge 172800 ]; then row idle "no commits, opened $(((now - at) / 86400)) days ago"
           else row new "no commits yet, opened $(((now - at) / 3600)) hours ago"; fi ;;
      esac
    elif [ "$noise" -gt 0 ]; then row safe "merged; $noise scratch files, so removing it needs --force"
    else row safe merged; fi
  }

  # Blocks end with a blank line, and the primary checkout comes first.
  first=1 path='' head='' branch='' locked='' gone=''
  while IFS= read -r line; do
    case $line in
      'worktree '*) path=${line#worktree } head='' branch='' locked='' gone='' ;;
      'HEAD '*) head=${line#HEAD } ;;
      'branch '*) branch=${line#branch refs/heads/} ;;
      locked*) locked=1 ;;
      prunable*) gone=1 ;;
      '') if [ -n "$first" ]; then first=''; else classify; fi ;;
    esac
  done <<EOF
$worktrees

EOF

  # Branches no worktree holds. One without commits has nothing in it to lose.
  path=-
  printf '%s\n' "$globs" | while IFS= read -r glob; do
    [ -n "$glob" ] || continue
    git for-each-ref --merged="$base" --format='safe %(refname:short) %(worktreepath)' "refs/heads/$glob"
    git for-each-ref --no-merged="$base" --format='unique-work %(refname:short) %(worktreepath)' "refs/heads/$glob"
  done | sort -u | while IFS=' ' read -r class branch held; do
    [ -z "$held" ] && [ "$branch" != "$main" ] || continue
    if [ "$class" = safe ]; then row safe "nothing $base lacks"
    else row unique-work "$(git rev-list --count "$base..refs/heads/$branch") not in $base, last $(git log -1 --format=%cr "refs/heads/$branch")"; fi
  done

  # On Windows a removed worktree can leave its folder while a process holds it.
  branch=-
  for path in "$trees"/*/; do
    path=${path%/}
    [ -d "$path" ] || continue
    case $(git -C "$path" rev-parse --absolute-git-dir 2>/dev/null) in "$common"/worktrees/*) continue ;; esac
    if [ -z "$(ls -A "$path")" ]; then row leftover empty; else row leftover "not empty"; fi
  done
  exit 0
fi

# The patterns must be literal text around {n} and {topic}, or a number read back
# from a branch could not be trusted.
for p in "$pattern" "$treepattern"; do
  case $p in *'{n}'*) ;; *) die "branch_pattern and worktree_pattern both need {n}: '$p'" ;; esac
  rest=${p%%'{n}'*}${p#*'{n}'}
  case $rest in *'{topic}'*) rest=${rest%%'{topic}'*}${rest#*'{topic}'} ;; esac
  case $rest in *[{}]*) die "only {n} and {topic} can be filled in: '$p'" ;; esac
done
# feature/session-{n}-{topic} is looked for as "session-<digits>", which also finds
# docs/session-<n>-log and the merge commits of branches since deleted.
stem=${pattern%%'{n}'*}
case $stem in */) ;; *) stem=${stem##*/} ;; esac
[ -n "$stem" ] || die "branch_pattern needs text before {n}: '$pattern'"
logstem=''
case $logpattern in *'{n}'*) logstem=${logpattern%%'{n}'*}; logstem=${logstem##*\}} ;; esac

# Sets used, the highest number in branches, history and logs, and top, which also
# counts the numbers taken here.
count() {
  read -r used top <<EOF
$({
    git for-each-ref --format='%(refname)' refs/heads refs/remotes
    git log --all --format=%s
    echo '=logs'
    [ -z "$logstem" ] || [ -z "$logs" ] || {
      ls "$primary/$logs" 2>/dev/null
      git ls-tree -r --name-only "$base" -- "$logs" ${archive:+"$archive"}
    }
    echo '=taken'
    ls "$claims" 2>/dev/null
  } | STEM=$stem LOGSTEM=$logstem awk '
    BEGIN { s = ENVIRON["STEM"] }
    $0 == "=logs" { s = ENVIRON["LOGSTEM"]; next }
    $0 == "=taken" { taken = 1; top = used; next }
    taken { if ($0 + 0 > top) top = $0 + 0; next }
    {
      while ((i = index($0, s)) > 0) {
        $0 = substr($0, i + length(s))
        if (match($0, /^[0-9]+/) && substr($0, 1, RLENGTH) + 0 > used) used = substr($0, 1, RLENGTH) + 0
      }
    }
    END { print used + 0, top + 0 }')
EOF
}

if [ "$cmd" = next ]; then count; echo $((top + 1)); exit; fi

case $topic in
  '') die "new needs a topic" ;;
  *[!A-Za-z0-9._-]*|.*|*.) die "a topic is letters, digits, dots and dashes: '$topic'" ;;
esac
mkdir -p "$claims" || die "cannot write $claims"
giveback() { rmdir "${claims:?}/${n:?}"; }
tries=0
while :; do
  count
  n=$((top + 1))
  if mkdir "$claims/$n" 2>/dev/null; then
    # A session opened by hand holds no directory, so look once more now.
    count
    [ "$used" -ge "$n" ] || break
    giveback
  fi
  tries=$((tries + 1))
  [ "$tries" -lt 50 ] || die "could not take a number in $claims"
done

fill() {
  f=${1%%'{n}'*}$n${1#*'{n}'}
  case $f in *'{topic}'*) f=${f%%'{topic}'*}$topic${f#*'{topic}'} ;; esac
  printf '%s' "$f"
}
branch=$(fill "$pattern")
# Git's own words are passed on: the session-title hook and /session-end both look
# for its "new branch '<name>'" to tell which session created a branch.
if [ "$mode" = branch ]; then
  path=$here
  git switch -c "$branch" "$base" 2>&1
else
  path=$trees/$(fill "$treepattern")
  # Checked first, because git creates the branch before it refuses the folder.
  if [ -e "$path" ] && [ -n "$(ls -A "$path")" ]; then
    giveback
    die "$path is in the way; nothing was created, and number $n is free again"
  fi
  git worktree add "$path" -b "$branch" "$base" 2>&1
fi
status=$?
if [ "$status" -ne 0 ]; then
  git rev-parse -q --verify "refs/heads/$branch" >/dev/null &&
    die "git reported a failure (perhaps a hook), but $branch exists and keeps number $n. Look at it before going on"
  giveback
  die "nothing was created, and number $n is free again"
fi
printf '%s\n' "$branch" > "$claims/$n/branch"
printf 'session: %s\nbranch: %s\npath: %s\n' "$n" "$branch" "$path"
