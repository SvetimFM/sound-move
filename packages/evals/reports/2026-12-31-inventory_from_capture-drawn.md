**Drawn scenes, not photos.** Simple illustrations made for this comparison. They show whether a model reads a picture, counts and follows the format. They say little about real rooms, clutter or bad light, which stay unmeasured.

# Eval report: inventory_from_capture

| Adapter | Model | Cases | Failures | Item recall | Item precision | Quantity accuracy | Volume-range coverage | Room-total coverage | Total cost (micro-USD) | Avg latency (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 4 | 0 | 0.85 | 0.79 | 0.88 | 0.69 | 0.50 | 15215 | 20460.5 |
| adaption | glm-5.3-flash | 4 | 1 | 0.66 | 0.70 | 0.75 | 0.39 | 0.75 | 5160 | 79995.3 |
| adaption | qwen4-35b-a3b | 4 | 0 | 0.80 | 0.70 | 0.90 | 0.54 | 1.00 | 5542 | 5244.5 |
| adaption | gemma-4-31b-it | 4 | 0 | 0.80 | 0.74 | 0.96 | 0.50 | 0.50 | 5520 | 11924.5 |
| adaption | qwen3.5-397b | 4 | 0 | 0.95 | 0.95 | 0.91 | 0.11 | 0.25 | 63622 | 36186.3 |

## Calls

Median and longest wait are per answer, with any repair included and time spent queueing for the rate limit left out. An answer stopped by the rate limit (429) was asked for again. Adaption bills in credits. Its price per credit isn't published, so the micro-USD figures above assume a high one (`ASSUMED_MICRO_USD_PER_CREDIT`).

| Adapter | Model | Answers | Calls | Median wait (s) | Longest (s) | Tokens in | Tokens out | Credits | Provider errors |
|---|---|---|---|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 4 | 6 | 20.3 | 22.7 | 11632 | 3431 | 0.00761 | 2 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | glm-5.3-flash | 4 | 4 | 87.6 | 120.0 | 10068 | 2139 | 0.00258 | 1 x adapter "adaption": request aborted (the caller's AbortSignal fired) |
| adaption | qwen4-35b-a3b | 4 | 6 | 4.0 | 9.2 | 12444 | 5621 | 0.00277 | 2 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | gemma-4-31b-it | 4 | 7 | 12.7 | 18.6 | 10591 | 5311 | 0.00276 | 3 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | qwen3.5-397b | 4 | 7 | 36.8 | 45.0 | 18658 | 7572 | 0.03676 | 1 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
