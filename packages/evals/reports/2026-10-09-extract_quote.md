# Eval report: extract_quote

**FakeAdapter smoke report.** `ANTHROPIC_API_KEY` was not set when this was generated, so this
run used a scripted FakeAdapter that echoes each case's own gold answer
(`pnpm evals run extract_quote --candidates fake:smoke-1`) rather than a real model. It proves
the pipeline (corpus -> runTask -> scoring -> span-accuracy check -> report) end to end; the
perfect score is by construction (the synthesized gold output carries no spans at all, hence
span accuracy 1.00 trivially), not a quality measurement of any candidate model.

| Adapter | Model | Cases | Failures | Avg field score | Span accuracy | Total cost (micro-USD) | Avg latency (ms) |
|---|---|---|---|---|---|---|---|
| fake | smoke-1 | 22 | 0 | 1.00 | 1.00 | 2200 | 5.0 |
