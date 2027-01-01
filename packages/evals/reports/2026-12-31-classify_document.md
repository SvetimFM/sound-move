# Eval report: classify_document

| Adapter | Model | Cases | Failures | Avg score | Total cost (micro-USD) | Avg latency (ms) |
|---|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 14 | 0 | 0.86 | 4614 | 1452.4 |
| adaption | glm-5.3-flash | 14 | 3 | 0.57 | 1801 | 16176.6 |
| adaption | qwen4-35b-a3b | 14 | 0 | 0.79 | 1019 | 680.1 |
| adaption | gemma-4-31b-it | 14 | 0 | 1.00 | 1472 | 1603.8 |
| adaption | glm-5.2 | 14 | 0 | 0.93 | 20313 | 1243.6 |
| adaption | qwen3.5-397b | 14 | 0 | 1.00 | 10000 | 991.1 |

## Calls

Median and longest wait are per answer, with any repair included and time spent queueing for the rate limit left out. An answer stopped by the rate limit (429) was asked for again. Adaption bills in credits. Its price per credit isn't published, so the micro-USD figures above assume a high one (`ASSUMED_MICRO_USD_PER_CREDIT`).

| Adapter | Model | Answers | Calls | Median wait (s) | Longest (s) | Tokens in | Tokens out | Credits | Provider errors |
|---|---|---|---|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 14 | 17 | 1.1 | 3.3 | 6933 | 187 | 0.00231 | 3 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | glm-5.3-flash | 14 | 20 | 20.6 | 30.0 | 5233 | 226 | 0.00090 | 6 x adapter "adaption": rate limited (429, rate_limit_exceeded); 3 x adapter "adaption": request aborted (the caller's AbortSignal fired) |
| adaption | qwen4-35b-a3b | 14 | 17 | 0.6 | 1.5 | 7292 | 194 | 0.00051 | 3 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | gemma-4-31b-it | 14 | 16 | 0.7 | 13.0 | 7316 | 217 | 0.00074 | 2 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | glm-5.2 | 14 | 21 | 0.9 | 4.4 | 6709 | 173 | 0.01016 | 7 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | qwen3.5-397b | 14 | 18 | 1.0 | 1.3 | 7138 | 306 | 0.00500 | 4 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
