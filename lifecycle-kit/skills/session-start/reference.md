# session-start: why each guard exists

`SKILL.md` says what to do. This page says why, for the moment a step's reason
decides something. It loads only when read, so it costs a session nothing
otherwise. Moved out of `SKILL.md` in lifecycle-kit 0.3.5 to cut what every
session start pays for the skill's text.

## The preflight's shared-checkout signal

Two sessions in one checkout take turns moving a single HEAD, so one session's
`git switch`, merge or rebase silently moves the working tree under the other.
A primary checkout parked on a feature branch, with no other worktree listed,
means another session probably left its branch there. The worktree option
exists to isolate from it (`.claude/rules/workflow.md`, "Concurrent sessions:
one worktree each").

## Starting in a leftover folder

On Windows, `git worktree remove` deregisters a worktree but cannot delete its
folder while a process still has it open, often the terminal or agent that
started there. The folder stays behind, empty. A later session can open in it
from a recent-folders list or a terminal that reopens where it was. Claude Code
then takes that folder as the project. It reads `CLAUDE.md` from every folder
above it, but `.claude/settings.json` only from the folder it started in, so
none of the repository's hooks run for that session. When `worktree_dir` is
inside the repository, git still works there, so nothing else notices. The
only fix is to start again from the primary checkout.

## Open sessions and their age

A worktree with no commit for days is either long work or a session that was
abandoned without finalizing. The briefing names it so the user can decide,
because nothing else surfaces it until a cleanup sweep.

## Reading the log in part

The latest log is read for its next steps, build status and commit anchor.
Reading it whole spends the session's context on narrative the briefing does
not print, on every session start.

## Work items and the branch that takes them

An item is taken while a live session branch carries its topic. There is no lock
file, so there is nothing to give back when a session dies: the branch is merged,
or deleted, and the item is ready again. It also means a topic typed differently
does not take the item, which is why the skill uses the printed topic exactly.
The items are read from the integration ref, because the local `main` a session
starts on may be behind it.

## Re-read before asking

Steps 2 to 6 are minutes of reading, so step 1's fetch is that stale when step
7 arrives. Under a parallel session the window is wide enough for an offered
branch to stop existing, or for the number about to be minted to be claimed by
someone else. Everything step 6 printed is a claim about the past; step 7 is
where it has to become true.

## Why `N` is computed from three sources

Taking the highest log number plus one let two sessions independently pick 99,
because nothing checked branches. A concurrent session can claim a number on a
branch that has no log yet. The `[._]` in the log glob matches both the
suffixless `_session_N.md` and the suffixed `_session_N_<topic>.md`; a bare
`_N_` misses the first.

## Why the claim is the create

The pre-flight is a read, and the read goes stale the moment the question is
put to the user: the re-read happens before `AskUserQuestion` and the branch is
created after it, so `N` is trusted across a full human turn. The second
recorded collision happened in that window: two sessions in one repo both
minted 42, the second re-reading while the first had not yet created its
branch, then creating its own worktree minutes later against a number that was
by then taken. Its pre-flight passed, correctly, and was stale when acted on.

A better read cannot close this; only a later one can. Creating the ref and
testing for it are one atomic operation in `git switch -c` and
`git worktree add -b`, so the refusal is the only check that cannot be stale.
This is `workflow_rule`'s assert-then-reconcile applied to the one step that
was still assuming: let the operation that changes the world report what it
found.

## Why the path claim never retries

`claim_command` claims files, not the number. A refusal means another session
holds some of them, and what to do next (claim fewer, wait, ask the holder) is
the user's call, usually spelled out in the command's own output. Retrying,
re-minting or removing the new checkout would hide that.

## Why the base is the integration ref

Branching off the local `main` ref, or the working tree, carries any stray
commit on it into the session. A freshly fetched integration ref removes the
stale-base problem at its source.
