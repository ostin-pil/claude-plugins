# Cut what closing a session loads

- done_when: session-end, finalize-worktree, cleanup-worktrees, session-report and forges/none.md together are under 40 KB, and the benchmark scenarios still pass

They are about 66 KB today. session-start had the same problem, and 0.3.5 fixed it by
moving the reasons to reference.md. The merge and reconcile steps could become a
script, as opening a session now is.
