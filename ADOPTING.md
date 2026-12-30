# Adopting the kit in a repo

Two parts: install the plugins once per machine, then set up each repo. The
per-repo setup is mostly one manifest file, and the paste-to-Claude prompt below
writes it for you by inspecting the repo.

## 1. Install the plugins (once per machine)

```
/plugin marketplace add ostin-pil/claude-plugins
/plugin install lifecycle-kit@ostin-pil-plugins
/plugin install prose-mint@ostin-pil-plugins
/plugin install knowledge-kit@ostin-pil-plugins
```

The plugins are user-scoped, so once installed they're available in every
project. To try the marketplace from a local checkout before it's on GitHub:
`/plugin marketplace add ~/Projects/claude-plugins`.

### First use: warm the prose-mint MCP cache

The prose-mint plugin ships an MCP server launched with `uvx --from 'prose-mint[mcp]' prose-mint-mcp`. On a cold uvx cache the first connect has to download fastmcp and prose-mint, and that can overrun Claude Code's MCP connect window, so right after install the server may show "Failed to connect" even though it is healthy. Warm the cache once and reconnect:

```
uvx --from 'prose-mint[mcp]' prose-mint-mcp </dev/null
```

That resolves and downloads the server, starts it, and exits on EOF. Then run `/mcp` to reconnect (or restart the session) and it connects warm in a few seconds. From a local checkout, `prose-mint/bin/warm-mcp-cache` wraps the same command. The bundled prose-mint CLI and the `/prose-check` skill work regardless; only the MCP server needs the warm-up.

## 2. Set up a repo (paste this to Claude Code from the repo root)

> Set this repo up to use the lifecycle-kit, prose-mint, and knowledge-kit plugins.
>
> 1. If `/session-start` isn't available, install the plugins first (see the marketplace add + install commands in the kit's ADOPTING.md).
> 2. Inspect the repo to infer the **build command(s)**, the **test command(s)**, and a **glob that marks a code change** (e.g. `*.ts`, `*.go`, `*.py`, `*.rs`). Read whatever manifest exists: `package.json`, `Cargo.toml`, `go.mod`, `pyproject.toml`, `Package.swift`, `Makefile`, `build.gradle`. Not every project has a real build step or a real test step; when there is none, set that field to `none` rather than inventing one. Most Python libraries have no build step, and an editable or dependency install (`pip install -e .`) counts as setup rather than a build. One exception to declining a test step: a repo whose code is shell scripts with no test framework should use `shellcheck` over those scripts (for example `shellcheck scripts/*.sh`) as its test command, the conventional check for shell. If ambiguous, ask me before guessing.
> 3. Create `.claude/lifecycle-manifest.md`: start from lifecycle-kit's `lifecycle-manifest.template.md`, then append knowledge-kit's `manifest-keys.md` block. Fill `product_name`, `build_commands`, `test_commands`, `code_globs`, `knowledge_dir`, and `log_dir`. Keep the git/branch/worktree/log defaults unless this repo's conventions differ. Set every optional knob (`prose_gate`, `code_reviewer`, `plan_doc`, `subpkg_guard`, and `issues_file`) to `none` unless the repo already has that thing. Wire `prose_gate` to prose-mint only if I want the prose gate enforced. Ask me whether to set `decisions` and `work_items` to directories; both are off by default.
> 4. Ask me whether to copy the optional knowledge-kit templates: the `knowledge/` skeleton (a routing README), the generic `prose-style` rule into `.claude/rules/`, and the two git hooks into `.git/hooks/` (`chmod +x` them). Only copy what I confirm and what doesn't already exist.
> 5. Set `forge` from `git remote -v`: `github` for a GitHub remote, `forgejo` for Forgejo or Gitea (which also needs `forge_url` and `forge_repo`). With no remote by choice, set `forge: none`, `requires_remote: false`, and `integration_ref` to the local main branch; sessions then merge locally.
> 6. Show me the resulting `.claude/lifecycle-manifest.md` and a one-line summary of what you set, what you copied, and what I should review. Don't commit anything until I've reviewed it.

## 3. Manual fallback

If you'd rather do it by hand:

1. Copy `lifecycle-kit/lifecycle-manifest.template.md` to
   `.claude/lifecycle-manifest.md`, then append the YAML block from
   `knowledge-kit/manifest-keys.md` inside the same fence.
2. Edit `product_name`, `build_commands`, `test_commands`, `code_globs`,
   `knowledge_dir`. The rest of the defaults suit most GitHub
   projects.
3. Optional: copy `knowledge-kit/templates/knowledge/` to `./knowledge/`, the
   `prose-style` rule to `.claude/rules/`, and the git hooks to `.git/hooks/`
   (`chmod +x`). See `knowledge-kit/README.md` for the exact commands.

## What each plugin needs from the repo

| Plugin | Required | Optional |
| --- | --- | --- |
| lifecycle-kit | `.claude/lifecycle-manifest.md` with `product_name`, `build_commands`, `test_commands`, `code_globs`; a forge (`github`, `forgejo` or `none`) | tune git/branch/log keys |
| prose-mint | nothing | a `.prose-mint.toml` for per-repo scope and thresholds |
| knowledge-kit | the `knowledge_*` keys appended to the manifest | a `decisions` directory, the `knowledge/` skeleton, the prose-style rule, the git hooks |

## Preconditions

The finalize lifecycle needs to know where a session's work is merged, which is the
`forge` key: a pull request on GitHub (the default) or on Forgejo, or a local merge
with `forge: none` in a repo that has no remote by choice. `forges/none.md` in
lifecycle-kit says what that last one gives up.

On GitHub, check once that the repository deletes merged branches
(`gh api repos/{owner}/{repo} --jq .delete_branch_on_merge` should print
`true`; `-X PATCH -F delete_branch_on_merge=true` turns it on). The finalize
lifecycle reconciles a surviving remote branch either way, but with the setting
off it does so on every single merge and nothing tells you.
