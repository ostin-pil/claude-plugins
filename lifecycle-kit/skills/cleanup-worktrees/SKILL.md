---
name: cleanup-worktrees
description: Prune stale worktrees and their branches whose work is already in main
allowed-tools: Bash Read
---

Sweep leftover worktrees under `worktree_dir` and the branches they reference.
Counterpart to `/finalize-worktree`: finalize handles the happy path (merge and
remove one worktree), this handles what piles up around it, from sessions that
were abandoned or crashed, or whose work landed another way.

## Project configuration

The manifest is this skill's configuration. If
`$(git rev-parse --show-toplevel)/.claude/lifecycle-manifest.md` does not exist, the
project has not adopted the kit: say so, offer to create it, and stop. Never infer
the keys and run anyway. The kit ships the template as
`lifecycle-manifest.template.md`; locate the installed copy with
`find ~/.claude/plugins -path '*lifecycle-kit*' -name lifecycle-manifest.template.md | head -1`.
The marketplace's `ADOPTING.md` carries a repo-inspecting setup prompt.

A key in `code font` (`worktree_dir`, `orphan_branch_globs`, `scratch_paths`)
means that key's manifest value. The script below reads them itself, and one the
manifest leaves out only means there is nothing of that kind to look for.

## Safety rule

A worktree or branch is **safe to delete** only when its work was merged into
the integration ref and nothing in it is uncommitted. Having no commits the
integration ref lacks is not enough: a session opened a minute ago has none
either, and deleting its worktree pulls the folder out from under a live session.
`lifecycle-sessions.sh` tells the two apart, so take its class as given and never
work one out from a commit count.

## Process

### Phase 1 — Classify

Run `lifecycle-sessions.sh list` (in this plugin's `bin/`, on `PATH`). It fetches,
then prints one line per worktree other than the primary, per branch matching
`orphan_branch_globs` that no worktree holds, and per leftover folder: class,
branch, path, note, separated by tabs. If it fails, report that and stop.

| Class | Meaning | What this skill does |
|---|---|---|
| `safe` | merged, nothing uncommitted beyond `scratch_paths` | offers to delete it |
| `idle` | no commits, opened two or more days ago | names it with its age, and deletes it only if the user picks it by name |
| `new` | no commits yet, younger than that | reports it as probably a live session, and leaves it |
| `unique-work` | commits the integration ref lacks | reports it, never deletes it |
| `dirty-real` | uncommitted changes to real files | reports it, never deletes it |
| `locked` | locked, often by a running agent | leaves it |
| `current` | the worktree this runs in | leaves it |
| `gone` | registered, but the folder is missing | clears it with `git worktree prune` |
| `leftover` | a folder no worktree owns | offers `rmdir` if it is empty, otherwise reports it |

If it said it could not fetch, say so: a branch merged elsewhere since then still
shows as `unique-work`.

### Phase 2 — Report, then confirm

Show the rows as a table, then list what will be removed if the user confirms:
the `safe` worktrees and branches, the `gone` entries and the empty leftover
folders. Ask about `idle` ones separately, by name.

**Always get explicit confirmation before deleting.** Use AskUserQuestion if the
situation is non-trivial, otherwise a direct prompt.

### Phase 3 — Execute

The confirmation took time, so run `lifecycle-sessions.sh list` again and act
only on rows that still have the class the user confirmed. Then:

1. `git worktree remove <path>` for each worktree. Without `--force`, git itself
   refuses one that has changed since. Add `--force` only where the note says the
   leftovers are scratch files.
2. `git branch -d <branch>` for each branch, after its worktree is gone. Git can
   refuse a merged branch whose upstream is gone or behind. Only then, and only
   for a row that is still `safe`, use `git branch -D <branch>`: the class is the
   proof that the work landed. `/finalize-worktree` has no such proof in hand, so
   it never uses `-D`.
3. `git worktree prune -v` to clear stale entries.
4. `rmdir <folder>` for each empty leftover folder, and for each folder step 1
   deregistered but could not delete. `rmdir` removes only an empty folder, so it
   cannot lose work. If it fails because a process holds the folder, report the
   folder and move on. Never `rm -r`.

Leave the `worktree_dir` directory itself in place; later sessions reuse it.

### Phase 4 — Verify

Run `lifecycle-sessions.sh list` once more. What it still prints is what was kept.
Report one line: `Removed N worktrees, M branches and K leftover folders. P kept
(reason).`

## Out of scope

This skill only touches worktrees and their branches. If the primary checkout has
other untracked files, **flag them** in the final report but do not delete them.

## Arguments

- No arguments: sweep everything the script lists.
- `$ARGUMENTS` = `--dry-run`: classify and report only; delete nothing.
