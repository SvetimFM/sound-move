**FakeAdapter smoke report.** No private corpus was available (or `ANTHROPIC_API_KEY` was not set) when this was generated, so this run used a scripted FakeAdapter that echoes each case's own gold answer rather than a real model. It proves the pipeline (corpus -> runTask -> scoring -> report) end to end; the scores are by construction, not a quality measurement of any candidate model for packing_guidance.

# Eval report: packing_guidance

| Adapter | Model | Cases | Failures | Required warnings | Steps actionable | No prohibited advice | Hazards flagged | Disassembly mentioned | Total cost (micro-USD) | Avg latency (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| fake | smoke-1 | 6 | 0 | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 600 | 5.0 |
