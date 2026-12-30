# knowledge-kit manifest keys

knowledge-kit's skills read the same project-level `.claude/lifecycle-manifest.md`
that lifecycle-kit uses; they only borrow it as a config store. Append the block
below to that manifest (inside the YAML fence). If you do not run lifecycle-kit,
the keys still work: the skills resolve them by reading the file.

Two of the keys the skills read, `log_dir` and `research_dir`, are already in
lifecycle-kit's template, so set them once and both kits read them. So are
`work_items`, which the audit leaves alone, and `issues_file`, which can name an older
log kept by hand. The rest are knowledge-kit's own.

```yaml
# knowledge base (knowledge-audit)
knowledge_dir: knowledge             # project-internal docs root (knowledge-audit scans this)
research_dir: research               # scanned recursively (research/**/*.md); shared with lifecycle-kit
audit_stale_days: 90                 # flag docs with no commit in this many days

# decisions, one file each (the decisions skill; lifecycle-kit shows what waits)
decisions: none                      # a directory, e.g. docs/decisions; none turns it off
```
