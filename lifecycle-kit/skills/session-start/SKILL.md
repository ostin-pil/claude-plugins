---
name: session-start
description: Brief the user on where the project left off and suggest the next slice, using recent session logs, git history, and the roadmap
allowed-tools: Bash Read Glob Grep AskUserQuestion
---

Produce a concise in-chat briefing for starting a new work session, then open
the session on a clean per-session branch born off the integration ref. Repo
content is read-only. Counterpart to `/session-end`: this is "where am I?",
that is "wrap it up". Why each guard below exists is in `reference.md` beside
this file; read it only when a step's reason matters to a decision.

## Project configuration

Read `$(git rev-parse --show-toplevel)/.claude/lifecycle-manifest.md` first. If
it does not exist, the project has not adopted the kit: say so, offer to create
it, and stop. Never infer the keys and run anyway. The kit ships the template as
`lifecycle-manifest.template.md`
(`find ~/.claude/plugins -path '*lifecycle-kit*' -name lifecycle-manifest.template.md | head -1`),
and the marketplace's `ADOPTING.md` carries a setup prompt.

A key in `code font` (`log_glob`, `log_dir`, `log_pattern`, `log_index`,
`log_archive`, `branch_pattern`, `worktree_dir`, `worktree_pattern`,
`issues_file`, `plan_doc`, `claim_command`, `work_items`, `decisions`) means that key's manifest value, and
a `<key>` placeholder in a command is replaced by it before running. Prose that
says `main`, `origin/main` or `feature/*` means the project's own values.

## Argument

`$ARGUMENTS` is an optional focus area. If given, bias the suggested next slice
toward it. If absent, suggest broadly.

## Steps

1. **Preflight.** `git fetch <remote> --prune 2>/dev/null` (offline is fine).
   Compare `git rev-list --left-right --count <integration_ref>...<local_main>`
   and `git rev-list --left-right --count <local_main>...HEAD`, and read
   `git worktree list` and `git rev-parse --git-dir` (a path with `/worktrees/`
   means a linked worktree). Flag in the briefing:
   - local `main` behind the integration ref, or ahead of it with stray direct
     commits (under one-PR-per-session those should not exist);
   - `HEAD` on a `feature/*` branch when the user expects `main`, or the reverse;
   - **shared-checkout collision:** the primary checkout, not a linked worktree,
     sits on a non-`main` branch while `git worktree list` shows only that one
     checkout. Treat it as stop-and-isolate, and lead step 7 with the worktree
     option;
   - **started in a leftover folder:** the current directory is under
     `<worktree_dir>`, but no entry in `git worktree list` holds it. Stop:
     say so first, ask the user to start this session again from the primary
     checkout, and skip step 7;
   - **open sessions and their age:** for each other linked worktree, its branch
     and the age of its last commit (`git log -1 --format=%cr <branch>`). Name
     any with no commit for two days or more, since it may be abandoned.

   Keep `git rev-parse <integration_ref>` and the worktree list as the
   **preflight snapshot** for step 7.

2. **Read the latest log, in part.** `ls <log_glob> | sort | tail -3`; take the
   lexicographically last match of `log_pattern` (the glob skips `log_index` and
   `log_archive`; if dates tie, prefer the highest `N`, and a log without a
   worktree suffix). Read its head (title, date, branch line) and only the
   sections the briefing needs: `## What's next` (or the nearest equivalent),
   `## Build status` and `## Commits`. List the headings with
   `grep -n '^## ' <log>` and read those ranges; read the whole log only when
   those sections are missing.

3. **Diff against git.** Take the last commit hash from the log's
   `## Commits` (if it has none, use the merge-base of the session branch with
   the integration ref, or the previous log's last commit). Run
   `git log --oneline <hash>..HEAD`, `git status --short` and
   `git branch --show-current`.

4. **Open follow-ups.** The log's `## What's next`, plus entries in
   `issues_file` (unless `none`) whose status is not Resolved or Closed. Read
   `issues_file` by its status lines or section headers, not in full. Dedupe.
   If `work_items` is set and not `none`, the items are the main list. Run
   `lifecycle-items.sh list --ref <integration_ref>` (in this plugin's `bin/`,
   on `PATH`), adding the thread's name if `$ARGUMENTS` names one. It prints
   id, topic, status, age in days and title in the project's order, and the
   counts on stderr. If it fails, say so; never report that as no items.
   If `decisions` is set and not `none`, also run
   `knowledge-decisions.sh list open proposed --ref <integration_ref>`
   (knowledge-kit's). Its rows, oldest first, are what waits for the user: show the
   count and the first three. If the command is missing, say knowledge-kit is off.

5. **`plan_doc`** (unless `none`): skim it only if a follow-up refers to it,
   to disambiguate. Don't quote it.

6. **Print the briefing**, about 30 lines, no emojis:
   - **Where we left off:** branch, last session number, what landed, build
     status, and every flag from step 1.
   - **Shipped since the last log:** step 3's commits, or "no commits since
     last log".
   - **Uncommitted work:** dirty files, or "clean tree".
   - **Open follow-ups:** step 4's list. Of the work items, show the counts,
     the first five that are ready, and any taken; not the rest.
   - **Suggested next slice:** one or two picks with a one-line reason each,
     biased by `$ARGUMENTS`, phrased as a recommendation. With work items, the
     first pick is the first ready one, unless `$ARGUMENTS` asks for other work.
     Read the picked item's file (`git show <integration_ref>:<path>`).

   If the latest log is several days old and `git log` shows much since, say the
   "what's next" list may be outdated.

7. **Branch birth.** A session is one branch and one PR. Its branch is born off
   a freshly fetched integration ref, never off the working tree or the local
   `main` ref.

   **Re-read before asking.** Re-run the fetch, then re-read
   `git rev-parse <integration_ref>`, `git worktree list`,
   `git branch -a --list '*session-*'` and `git status --short`, and compare
   with the preflight snapshot. If anything moved, correct the briefing first:
   name what moved, restate the lines that depended on it, and recompute the
   options. Never carry a stale option into the question, and never drop one
   silently: a vanished option usually means another session is live.

   **The number.** `lifecycle-sessions.sh next` (in this plugin's `bin/`, on
   `PATH`) prints the `N` this session would get, counted from logs, branches and
   history. It takes nothing, so the final number can be higher. This skill is the
   only one that mints `N`; later skills read it from the branch name. One
   session's own workstreams may share its `N` with distinct suffixes, so a
   session's identity is its log file name.

   Derive a one-word `<topic>` slug from `$ARGUMENTS` or the picked slice. For a
   work item, `<topic>` is exactly the topic `lifecycle-items.sh` printed: the
   branch carrying it is what marks the item taken. Then ask with `AskUserQuestion` how to open the session:
   - **New feature branch (default):** `lifecycle-sessions.sh new <topic> --branch`.
   - **New worktree (isolated or parallel work):** `lifecycle-sessions.sh new <topic>`.
     If step 1 flagged a shared-checkout collision, offer this first and mark
     it recommended.
   - **Stay on the current branch:** only for a trivial one-commit fix that
     will not become a session of its own.

   If step 3 found a dirty tree, do not switch or create: warn that the
   uncommitted work would follow the branch, and ask the user to handle it.

   **Create it with the script,** in a command of its own. It fetches, takes the
   number and creates the branch off `<integration_ref>` as one step, so two
   sessions cannot get the same `N`. Never create the branch with `git switch -c`
   or `git worktree add` yourself, and never pick a number for it.
   - For a work item, re-run `lifecycle-items.sh list` first: if it is now taken,
     say by which branch and stop, since another `N` would only build it twice.
   - On success it ends with `session:`, `branch:` and `path:`. If the number is
     not the one you showed, say plainly that another session is live in this repo.
   - On any failure, show its output and stop. The one exception is a manifest
     whose `branch_pattern` has no `{n}`: that project does not number sessions, so
     fill the pattern yourself and create the branch with git.

   **Then the path claim.** If `claim_command` is set and not `none`, run it
   once, verbatim, inside the checkout just created or switched, after the
   create succeeded and before anything else there. Skip it for **Stay on the
   current branch**. Its failure is not a collision: on a non-zero exit, show
   its output verbatim and stop. Do not retry it, change its arguments, mint
   another `N`, or remove the branch or worktree. On success, include what it
   printed in the report.

   Report the new branch or worktree path. For a worktree, work in it by its full
   path (`git -C <path>`): the shell can return to the primary checkout between
   commands, and an edit made there lands on `main`.

## Constraints

- Repo content is read-only: no Write, no Edit, no commits, no new files in the
  working tree.
- Git may only `fetch`, plus the one create through `lifecycle-sessions.sh new`,
  and that only when the user accepts step 7. No `git switch` to an existing
  branch, no `push`, `reset` or `merge`.
- Work items are read here, never edited. `/session-end` files and deletes them.
- The one project command this skill runs is `claim_command`, once, in the new
  checkout.
