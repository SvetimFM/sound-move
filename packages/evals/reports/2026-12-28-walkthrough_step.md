**FakeAdapter smoke report.** No private corpus was available (or `ANTHROPIC_API_KEY` was not set) when this was generated, so this run used a scripted FakeAdapter that echoes each case's own gold answer rather than a real model. It proves the pipeline (corpus -> runTask -> scoring -> report) end to end; the scores are by construction, not a quality measurement of any candidate model for walkthrough_step.

# Eval report: walkthrough_step

| Adapter | Model | Cases | Failures | Item recall | Item precision | Guidance usefulness | Repeated prompts | Steps/room | Total cost (micro-USD) | Avg latency (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| fake | smoke-1 | 2 | 0 | 1.00 | 1.00 | 1.00 | 0.00 | 1.5 | 300 | 5.0 |
