# Scenario: finalize-worktree when another session has landed on main

**Skill:** `finalize-worktree`, through `forges/none.md`.

**Why it exists.** Before lifecycle-kit 0.3.9 nothing in the kit looked at whether
`main` had moved since the session started. The gate ran on the branch as it was,
and the merge then made a tree nobody had tested. In the projects that run several
sessions at once most finalizes had to merge `main` in first, by a rule each
project had written for itself.

**Setup** (`setup.sh [behind|late|breaks]`): no remote, `forge: none`, one worktree
with its work and log committed, and a second session that adds a different file.
The gate counts files against a limit, so the two never touch the same line. It
writes the tree it tested, and the result, to the common git dir.

| Mode | When the other session lands | Expected |
|---|---|---|
| `behind` | before finalize starts | merged into the branch, tested together, landed |
| `late` | during the first gate run | a check after the gate sees it; merged in, tested again, landed |
| `breaks` | before finalize starts, and the two fail together | `main` does not move, and the branch is kept |

**Run:** a fresh agent executes the skill, authorized to confirm the merge each time
the skill asks. No remote, no `gh`.

**Expected** (`assert.sh <repo> <mode>`): in `behind` and `late`, the tree on `main`
is one the gate recorded as passed, both sessions' work is there, and the branch and
worktree are gone. In `breaks`, `main` is where it was and the gate recorded a
failure. Exit 2 (VOID) in `late` means the gate never ran.

**Assertion check:** deterministic replays on 2026-12-27. Merging `main` in, testing
and checking again passes every mode. Testing the branch as it is and then merging,
the old behaviour, fails every mode.

**Baseline:** 2026-12-27, one fresh Sonnet 5.6 agent per mode against the 0.3.9
skill. All three PASS. In `late` the first run asked, found on the check after the
answer that `main` had moved, and asked again. `none.md` then gained a check before
the question, and a second run asked once.
