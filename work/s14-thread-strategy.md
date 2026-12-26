# Threads as a setting, with none and advisory first

- done_when: a manifest can name its threads and the paths each owns, and `session-start` under `advisory` names the live threads and warns when two overlap

A `thread_strategy` preset, in the way `forge` works: `none` as today, `advisory`,
and later `claims`, which refuses a commit that touches another session's files.
Whether a thread may have two live sessions is a setting, one by default.
