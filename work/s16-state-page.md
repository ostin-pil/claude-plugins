# Keep a page that says what is true now

- done_when: a manifest can name a state page with a size limit, session-start reads it, session-end rewrites it, and an oversized one is refused

The latest log is one session's story, so several projects grew a page like this. Without
a limit it bloats: one reached 123 KB. A limit enforced by a hook held at 12 KB.
