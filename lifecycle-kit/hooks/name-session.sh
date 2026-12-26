#!/bin/sh
# lifecycle-kit UserPromptSubmit session title.
#
# Names a Claude Code session after its session branch, so the /resume picker
# tells sessions apart. Claude Code titles a session from its first prompt, which
# in an adopted project is almost always /session-start, so without this most of
# them read "Session start briefing".
#
# The title is the branch without its leading path: feature/session-12-search
# gives "session-12-search". A session that goes on to a second branch adds it:
# "session-12-search + 13-export". It is set at the first prompt after the branch
# is created, because that is when this hook next runs.
#
# Three things keep it from naming a session wrongly:
#   - The branch must match the manifest's branch_pattern. The pattern needs {n},
#     with only literal text before it; any other shape gets no titles.
#   - This conversation must have created the branch, by its own transcript. A
#     session that steps into another's worktree to read or finalize it does not
#     take that name.
#   - A title the user chose (/rename) is never replaced. session_title carries
#     only set titles, never the one Claude Code generated.
#
# Dependency-free on purpose: sh + git + grep + sed. It runs before every prompt,
# so it starts few
# processes, and searches the transcript last, only for a branch the title lacks.
#
# Non-blocking: prints nothing when there is nothing to name, and always exits 0.

# One pass over stdin. The first match of each key wins, and the same key inside
# the prompt's text has escaped quotes, so it cannot match. Paths get forward
# slashes; the title stays JSON-escaped, to be written back as it came.
title='' cwd='' transcript=''
while IFS=' ' read -r key value; do
  case $key in
    session_title) [ -n "$title" ] || title=$value ;;
    cwd) [ -n "$cwd" ] || cwd=$value ;;
    transcript_path) [ -n "$transcript" ] || transcript=$value ;;
  esac
done <<EOF
$(grep -oE '"(session_title|cwd|transcript_path)"[[:space:]]*:[[:space:]]*"([^"\\]|\\.)*"' |
  sed -E 's/^"([a-z_]+)"[[:space:]]*:[[:space:]]*"/\1 /; s/"$//; /^session_title/!s/\\\\/\//g')
EOF
[ -n "$cwd" ] || exit 0

# One git call for both facts: the checkout's root, then its branch.
root='' branch=''
{ IFS= read -r root; IFS= read -r branch; } <<EOF
$(git -C "$cwd" rev-parse --show-toplevel --abbrev-ref HEAD 2>/dev/null)
EOF
[ -n "$root" ] || exit 0

# No manifest: the project has not adopted the kit.
MANIFEST="$root/.claude/lifecycle-manifest.md"
[ -f "$MANIFEST" ] || exit 0

# The branch goes into JSON and a regex below; take only plain names.
case $branch in ''|*[!A-Za-z0-9._/-]*) exit 0 ;; esac

# The value may be quoted, and may carry a trailing comment or a carriage return.
pattern=''
while IFS= read -r line || [ -n "$line" ]; do
  case $line in branch_pattern:*) pattern=${line#branch_pattern:}; break ;; esac
done < "$MANIFEST"
pattern=${pattern#"${pattern%%[![:space:]]*}"}
case $pattern in
  \"*) pattern=${pattern#\"}; pattern=${pattern%%\"*} ;;
  *) pattern=${pattern%%[[:space:]]*} ;;
esac
case $pattern in *'{n}'*) ;; *) exit 0 ;; esac

# feature/session-{n}-{topic}: before = "feature/session-", stem = "session-".
before=${pattern%%'{n}'*}
stem=${before##*/}
case $branch in "$before"[0-9]*) ;; *) exit 0 ;; esac
name=$stem${branch#"$before"}

case $title in ''|"$stem"[0-9]*) ;; *) exit 0 ;; esac
case " + ${title#"$stem"} + " in *" + ${name#"$stem"} + "*) exit 0 ;; esac

# Created here: git's own "new branch '<branch>'", which both `worktree add -b`
# and `switch -c` print, or a command that asked for it, for when the output was
# cut or quiet. The second looks only inside a "command" value, since a branch
# that was merely offered to the user is in the transcript too.
[ -f "$transcript" ] || exit 0
if ! grep -qF "new branch '$branch'" "$transcript"; then
  literal=$(printf '%s' "$branch" | sed 's/\./\\./g')
  grep -qE "\"command\":\"([^\"\\\\]|\\\\.)*[[:space:]]-[bc] (\\\\\"|')?$literal([^A-Za-z0-9._/-]|\$)" "$transcript" || exit 0
fi

[ -z "$title" ] || name="$title + ${name#"$stem"}"
printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","sessionTitle":"%s"}}\n' "$name"
exit 0
