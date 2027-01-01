**FakeAdapter smoke report.** No private corpus was available (or `ANTHROPIC_API_KEY` was not set) when this was generated, so this run used a scripted FakeAdapter that echoes each case's own gold answer rather than a real model. It proves the pipeline (corpus -> runTask -> scoring -> report) end to end; the scores are by construction, not a quality measurement of any candidate model for inventory_from_capture.

# Eval report: inventory_from_capture

| Adapter | Model | Cases | Failures | Item recall | Item precision | Quantity accuracy | Volume-range coverage | Room-total coverage | Total cost (micro-USD) | Avg latency (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| fake | smoke-1 | 2 | 0 | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 200 | 5.0 |
