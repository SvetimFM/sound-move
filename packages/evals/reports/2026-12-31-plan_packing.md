**Synthetic inventory.** Review the individual outputs with a qualified packer before drawing conclusions from rubric scores.

# Eval report: plan_packing

| Adapter | Model | Cases | Failures | Avg score | Total cost (micro-USD) | Avg latency (ms) |
|---|---|---|---|---|---|---|
| adaption | gemma-4-31b-it | 5 | 0 | 0.82 | 4341 | 4774.8 |
| adaption | gemma-4-31b-it@low | 5 | 0 | 0.90 | 8179 | 18312.6 |
| adaption | qwen4-35b-a3b | 5 | 0 | 0.94 | 7424 | 3853.2 |
| adaption | qwen4-35b-a3b@low | 5 | 0 | 0.93 | 10591 | 6816.4 |
| adaption | glm-5.2 | 5 | 1 | 0.68 | 80350 | 10152.2 |
| adaption | glm-5.3-flash | 5 | 2 | 0.60 | 3000 | 54079.0 |
| adaption | deepseek-v4.1-flash-1017 | 5 | 5 | 0.00 | 11616 | 11995.4 |
| adaption | qwen3.5-397b | 5 | 5 | 0.00 | 61508 | 21613.8 |

## Calls

Median and longest wait are per answer, with any repair included and time spent queueing for the rate limit left out. An answer stopped by the rate limit (429) was asked for again. Adaption bills in credits. Its price per credit isn't published, so the micro-USD figures above assume a high one (`ASSUMED_MICRO_USD_PER_CREDIT`).

| Adapter | Model | Answers | Calls | Median wait (s) | Longest (s) | Tokens in | Tokens out | Credits | Provider errors |
|---|---|---|---|---|---|---|---|---|---|
| adaption | gemma-4-31b-it | 10 | 12 | 7.9 | 43.8 | 29940 | 10479 | 0.00626 | none |
| adaption | qwen4-35b-a3b | 10 | 20 | 5.0 | 8.4 | 49252 | 16798 | 0.00901 | none |
| adaption | glm-5.2 | 5 | 8 | 6.0 | 20.1 | 18745 | 3166 | 0.04018 | none |
| adaption | glm-5.3-flash | 5 | 7 | 66.1 | 120.0 | 11502 | 2133 | 0.00279 | 2 x adapter "adaption": request aborted (the caller's AbortSignal fired) |
| adaption | deepseek-v4.1-flash-1017 | 5 | 5 | 12.1 | 18.1 | 11972 | 1846 | 0.00581 | none |
| adaption | qwen3.5-397b | 5 | 9 | 17.7 | 38.0 | 22097 | 5314 | 0.03075 | none |
