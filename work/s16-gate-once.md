# Do not test the same tree twice

- done_when: a passing gate records the tree it tested, and session-end and finalize skip the gate only for that same tree

Seen in several projects; one has a gate of 10 to 17 minutes and ran it again with no
code change in at least four sessions. The opposite happened too: code committed after
the gate was never tested. Recording the tree fixes both.
