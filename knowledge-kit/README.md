<!-- prose-check: skip ai-attribution -->
# knowledge-kit

Knowledge-base skills for Claude Code, driven by the same per-project
`.claude/lifecycle-manifest.md` that lifecycle-kit uses. They keep a project's
accumulated insight from scattering: record what was decided where the next session
will find it, and audit the knowledge base for rot.

## What you get

Two skills, both invocable as slash commands:

| Skill | Does |
| --- | --- |
| `decisions` | Records, settles and looks up decisions, one file each: open, proposed, decided, rejected. Off until the manifest names a directory. |
| `knowledge-audit` | Scans tracked Markdown for orphaned docs, stale docs, session-log learnings that were never promoted to a durable home, and decisions left open. Read-only; prints a one-page report. |

Plus templates a consumer copies in: a starter `knowledge/` tree, a generic
`prose-style` rule, and two git hooks.

## Decisions, one file each

Set `decisions` to a directory, and each decision is `s<N>-<slug>.md` in it, after
the session that wrote it. A hand-kept decision log is one page that every session
edits, so parallel sessions conflict on it and race for the next number. Files do
neither.

A decision is `open` (a question), `proposed` (the agent's choice, standing until you
rule), `decided` or `rejected`. Only your own words make one decided. A later decision
names the one it `replaces`, and the old file stays as it was. `knowledge-decisions.sh
list open proposed` prints what waits for you, and lifecycle-kit's `session-start`
shows it when both plugins are enabled. The format is in `skills/decisions/SKILL.md`.

An existing log can stay where it is: the skill searches it, and new decisions go in
files.

## How the scripts are bundled

`knowledge-decisions.sh` needs only sh, git and awk. `knowledge-audit.sh` is a shim
over a stdlib-only Python script. They ship in
this plugin's `bin/`, which Claude Code adds to the Bash tool's PATH while the
plugin is enabled, so the skills call them by bare name. They are deliberately
**not** referenced through `${CLAUDE_PLUGIN_ROOT}`: that variable does not
reliably expand in skill-body Bash, whereas the `bin/`-on-PATH mechanism is the
documented one.

## Evidence

`knowledge-audit` is a deterministic script with a golden precision and recall
test (`benchmarks/knowledge`): 1.0 on both over the planted corpus, with the session
logs beside the knowledge folder and inside it.

The search rule in `decisions` (look in the session logs too, before answering that
there is nothing) comes from the retired `issues` skill, where it was the one
instruction that changed an outcome: without it, three of nine runs answered "no such
issue" when the only mention was in a log.

## Install

```
/plugin marketplace add ostin-pil/claude-plugins
/plugin install knowledge-kit@ostin-pil-plugins
```

## Per-project setup

1. **Manifest keys.** Append the block in `manifest-keys.md` to your
   `.claude/lifecycle-manifest.md` (the file lifecycle-kit already uses; if you
   don't run lifecycle-kit, create it with just these keys). At minimum set
   `knowledge_dir` and `log_dir`, and `decisions` to use the decision files.

2. **Knowledge skeleton (optional).** Copy `templates/knowledge/` into your repo
   to scaffold the directory the skills write into:
   ```
   cp -R <plugin>/templates/knowledge/ ./knowledge/
   ```
   It seeds a routing `README.md`. Skip it if you already have one.

3. **prose-style rule (optional).** `templates/rules/prose-style.md` is a generic
   policy that pairs with the prose-mint plugin. Copy it to
   `.claude/rules/prose-style.md` and adapt the scope.

4. **Git hooks (optional).** Two hooks live in `templates/git-hooks/`. Claude
   Code plugins can't install git hooks for you, so copy them in once:
   ```
   cp <plugin>/templates/git-hooks/commit-msg .git/hooks/commit-msg
   cp <plugin>/templates/git-hooks/prepare-commit-msg .git/hooks/prepare-commit-msg
   chmod +x .git/hooks/commit-msg .git/hooks/prepare-commit-msg
   ```
   `commit-msg` strips `Co-Authored-By` trailers; `prepare-commit-msg` appends a
   `Session-date:` trailer so a day's commits are grep-able as a unit. Both use
   BSD `sed` (macOS); on GNU/Linux drop the empty `''` after `-i` in `commit-msg`.

## Upgrading from 0.1

0.2.0 drops two skills that almost nobody used.

- **`issues`.** Your `issues_file` stays, and `session-start` still reads it. New bugs
  fit lifecycle-kit's work items, and new rulings fit `decisions`.
- **`session-archive`.** The `archive_*` manifest keys do nothing now and can go. Claude
  Code deletes transcripts after 30 days by default. To keep them longer, raise
  `cleanupPeriodDays` in your Claude Code settings; they stay on your machine as they
  are, secrets included. The last version with the archiver is 0.1.0, in git history.

See the monorepo's `ADOPTING.md` for the end-to-end adoption flow across
lifecycle-kit, prose-mint, and knowledge-kit.
