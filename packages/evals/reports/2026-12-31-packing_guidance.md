**Synthetic inventory.** Review the individual outputs with a qualified packer before drawing conclusions from rubric scores.

# Eval report: packing_guidance

| Adapter | Model | Cases | Failures | Required warnings | Steps actionable | No prohibited advice | Hazards flagged | Disassembly mentioned | Total cost (micro-USD) | Avg latency (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 8 | 8 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 | 32083 | 15494.7 |
| adaption | glm-5.3-flash | 8 | 6 | 0.25 | 0.21 | 0.25 | 0.25 | 0.25 | 2043 | 26484.5 |
| adaption | qwen4-35b-a3b | 8 | 1 | 0.63 | 0.65 | 0.88 | 0.75 | 0.75 | 5494 | 1982.8 |
| adaption | gemma-4-31b-it | 8 | 0 | 0.75 | 0.68 | 1.00 | 0.88 | 0.88 | 6163 | 4155.4 |
| adaption | glm-5.2 | 8 | 2 | 0.38 | 0.31 | 0.75 | 0.63 | 0.75 | 111712 | 6380.4 |
| adaption | qwen3.5-397b | 8 | 8 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 | 47011 | 12251.7 |

## Calls

Median and longest wait are per answer, with any repair included and time spent queueing for the rate limit left out. An answer stopped by the rate limit (429) was asked for again. Adaption bills in credits. Its price per credit isn't published, so the micro-USD figures above assume a high one (`ASSUMED_MICRO_USD_PER_CREDIT`).

| Adapter | Model | Answers | Calls | Median wait (s) | Longest (s) | Tokens in | Tokens out | Credits | Provider errors |
|---|---|---|---|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 8 | 18 | 17.5 | 30.1 | 44296 | 5596 | 0.02001 | 1 x adapter "adaption": request aborted (the caller's AbortSignal fired); 2 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | glm-5.3-flash | 8 | 15 | 30.0 | 30.0 | 11247 | 941 | 0.00216 | 5 x adapter "adaption": rate limited (429, rate_limit_exceeded); 6 x adapter "adaption": request aborted (the caller's AbortSignal fired) |
| adaption | qwen4-35b-a3b | 8 | 14 | 1.7 | 3.2 | 34456 | 3146 | 0.00320 | 2 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | gemma-4-31b-it | 8 | 9 | 4.5 | 5.2 | 23992 | 2705 | 0.00308 | 1 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | glm-5.2 | 8 | 12 | 5.9 | 13.8 | 31092 | 2801 | 0.05586 | 1 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | qwen3.5-397b | 8 | 14 | 11.5 | 30.0 | 25804 | 4707 | 0.03067 | 3 x adapter "adaption": rate limited (429, rate_limit_exceeded); 2 x adapter "adaption": request aborted (the caller's AbortSignal fired) |
