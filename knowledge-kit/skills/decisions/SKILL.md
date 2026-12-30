---
name: decisions
description: Record, settle and look up the project's decisions, one file each. Use when the user rules on something the project will be held to, when a question has to wait for the user, and before proposing something that may already have been settled or rejected.
allowed-tools: Bash Read Write Edit Grep Glob
---

Keep what the project decided where the next session will find it. A decision is
one file, so parallel sessions never edit the same page or take the same number.

## Project configuration

Read `.claude/lifecycle-manifest.md` first (resolve via
`$(git rev-parse --show-toplevel)/.claude/lifecycle-manifest.md`). `decisions` is
the directory, and `log_dir` is where the session logs are. If `decisions` is
missing or `none`, the project does not use this: say so, offer to set it to a
directory such as `docs/decisions`, and stop.

An older log the project keeps by hand, often named in `issues_file`, stays as it
is. Search it too, and never move its entries here unless the user asks.

## The file

`<decisions>/s<N>-<slug>.md`, where `<N>` is this session's number, from its branch
name (or the newest log's number outside a session branch):

```markdown
# The door is two metres tall

- status: decided
- date: 2026-01-31
- replaces: s12-door-height

Why, in a few lines: what it rules out, what was rejected and for what reason, and
links to the evidence.
```

- **The title is the decision itself,** as a statement someone can follow without
  opening the file. For an `open` one it is the question, and for a `rejected` one the
  idea that was turned down ("A minimap").
- **`status`** is `open` (a question nobody has answered), `proposed` (your choice,
  standing until the user rules on it), `decided` (the user ruled) or `rejected`.
  Only the user's own words make something `decided`. When you chose, it is
  `proposed`, however sure you are.
- **`date`** is the day it got that status.
- **`replaces`** is optional: the ids (file names without `.md`) that this one
  overturns. Leave the old file alone. It shows as replaced once this is `decided`. To
  overturn an entry of the older log, name that entry in the reason instead.

## Commands

- **No argument:** `knowledge-decisions.sh list open proposed` (in this plugin's
  `bin/`, on `PATH`), oldest first, as what waits for the user.
- **`add <text>`:** search first, below. If something settled says the same, write
  nothing and say where it stands. If it says the opposite and the user's words
  already overturn it, write the new one with `replaces`; if they may not have known,
  show it and ask. Then write the file, run
  `knowledge-decisions.sh check`, and commit it with the work it belongs to, or on
  its own. Never commit it to the integration branch directly.
- **`settle <id> <answer>`:** in that file, set the status and date, make the title
  the answer if it was a question, and add the reason, or that none was given. Keep
  what the text says about why it mattered, and keep the file name. Same check and
  commit.
- **`search <words>`:** grep `<decisions>`, the older log if there is one, **and the
  session logs in `<log_dir>`**. A decision that was only ever written in a log is
  easy to miss, so never answer that there is none before searching all three. Give
  each hit's wording and where it stands, and say when it was replaced. For one that is
  only in a log, offer to record it.

## Rules

- One decision per file. Two rulings from one conversation are two files.
- Write what the user decided, not more. If their words leave something open, that
  part is its own `open` file.
- Record your own choice as `proposed` when a later session could undo it or argue it
  again without knowing why. Leave out what the code already makes plain.
- What still has to be built is not a decision. File it where the project keeps its work
  (lifecycle-kit's `work_items`, if set), or tell the user it is still to do.
- Never delete a file here. A decision that no longer holds is replaced or rejected,
  so that nobody proposes it again.
