# Check a PR's base and checks before merging it

- done_when: finalize refuses a PR whose base is not pr_base, and names any failing check in the merge question

One PR was merged into its parent branch and had to be landed again, and one was merged
with a failing check. Since 0.3.9 the merge names the commit it expects; the base and
the checks are still unread.
