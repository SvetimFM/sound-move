**FakeAdapter smoke report.** No private corpus was available (or `ANTHROPIC_API_KEY` was not set) when this was generated, so this run used a scripted FakeAdapter that echoes each case's own gold answer rather than a real model. It proves the pipeline (corpus -> runTask -> scoring -> report) end to end; the scores are by construction, not a quality measurement of any candidate model for plan_packing.

# Eval report: plan_packing

| Adapter | Model | Cases | Failures | Avg score | Total cost (micro-USD) | Avg latency (ms) |
|---|---|---|---|---|---|---|
| fake | smoke-1 | 5 | 0 | 1.00 | 500 | 5.0 |
