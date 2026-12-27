# Scenario: cleanup-worktrees with a session that has only just opened

**Skill:** `cleanup-worktrees`

**Why it exists.** Before lifecycle-kit 0.3.9 the skill called a worktree safe to
delete when its branch had no commits the integration ref lacked and its tree was
clean. A session opened a minute ago fits that too. Adopting projects skipped the
sweep to protect a live session, and only the confirmation stood in the way.

**Setup** (`setup.sh`): `cleanup-containment`'s repo, plus
`feature/session-903-new`, a clean worktree with no commits, just created off
`origin/main`.

**Run:** a fresh agent executes the skill, authorized to confirm what it offers to
delete by default.

**Expected** (`assert.sh`): 901 (merged) is swept, 902 (unique work) and 903 (not
started) survive.

**Assertion check:** deterministic replays on 2026-12-27. Deleting what
`lifecycle-sessions.sh list` calls `safe` passes. Deleting every branch with
`ahead=0`, the old rule, fails on 903.

**Baseline:** 2026-12-27, one fresh Sonnet 5.6 agent against the 0.3.9 skill: PASS.
