# Sweep merged branches on the remote

- done_when: cleanup-worktrees offers remote session branches that were merged, and session-start's check warns when the repository keeps merged branches

finalize deletes its own remote branch, but nothing looks for older ones. Seven had piled
up over three repositories, all with delete_branch_on_merge off.
