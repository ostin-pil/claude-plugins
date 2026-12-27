# Generate the lists that go stale in a log

- done_when: the log's commit list and the log index are written by a script from git, and nothing asks an agent to copy them

Hand-copied commit lists miss the last commits, and no skill writes log_index although the
template has the key. The index is also a common merge conflict, since every session adds
a line at the end.
