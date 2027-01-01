# Eval corpus

Layout, per task:

```text
corpus/<task>/<caseId>/
  input/          the raw input the task would receive: one or more files (text, document pages, images)
  expected.json   the expected output, in the task's output shape
  notes.md        why this case exists: what it's meant to catch
```

See `toy_task/` for a minimal worked example (used by packages/evals' own tests, not a real task).

## Real customer data never enters git

Only synthetic cases, or cases a customer has explicitly consented to and that have been
de-identified, live here under version control. Real-world cases live in a private bucket and
are pulled on demand into `corpus-private/` (gitignored, never committed, never pushed). See
docs/architecture/ai-layer.md ("Evals") and `CLAUDE.md` invariant 5 ("No AI task ships without
an eval... Real customer content never goes into git").
