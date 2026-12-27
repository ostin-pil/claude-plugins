# Open sessions in a worktree by default

- done_when: session-start recommends a worktree unless the manifest says otherwise, and the docs say what branch mode costs

Most adopting projects tell the skill to do this already. Branch mode leaves main
checked out nowhere, which blocks a local merge, and lets two sessions move one HEAD.
An opt-in hook that refuses to switch the primary checkout off main belongs here too.
