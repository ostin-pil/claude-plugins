# A read-only check of the lifecycle's own rules

- done_when: one command reports missing trailers, duplicate session numbers, logs that omit commits, a merge whose tree is not its branch's, and manifest keys that are new or unknown

Projects repeat this audit by hand every few weeks. It should also name the plugin version
in use, since a fix that was merged but not installed has looked like a bug.
