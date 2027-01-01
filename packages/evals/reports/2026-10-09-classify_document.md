# Eval report: classify_document

**FakeAdapter smoke report.** `ANTHROPIC_API_KEY` was not set when this was generated, so this
run used a scripted FakeAdapter that echoes each case's own gold answer
(`pnpm evals run classify_document --candidates fake:smoke-1`) rather than a real model. It
proves the pipeline (corpus -> runTask -> scoring -> report) end to end; the perfect score is
by construction, not a quality measurement of any candidate model.

| Adapter | Model | Cases | Failures | Avg score | Total cost (micro-USD) | Avg latency (ms) |
|---|---|---|---|---|---|---|
| fake | smoke-1 | 12 | 0 | 1.00 | 1200 | 5.0 |
