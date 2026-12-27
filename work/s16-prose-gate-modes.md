# Split prose_gate into docs and PR body

- done_when: the manifest names one command for the docs and one for a body on stdin, and each skill calls the one it means

finalize calls prose_gate with --stdin, as a script that reads a body. Several manifests,
this one included, set it to `bulk --strict .`, which scans files, so the agent works out
the right command by hand each time.
