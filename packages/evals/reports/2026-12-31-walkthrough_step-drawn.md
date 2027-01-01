**Drawn scenes, not photos.** Simple illustrations made for this comparison. They show whether a model reads a picture, counts and follows the format. They say little about real rooms, clutter or bad light, which stay unmeasured.

# Eval report: walkthrough_step

| Adapter | Model | Cases | Failures | Item recall | Item precision | Guidance usefulness | Repeated prompts | Steps/room | Total cost (micro-USD) | Avg latency (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 3 | 2 | 0.27 | 0.89 | 1.00 | 0.00 | 1.3 | 9677 | 7818.5 |
| adaption | glm-5.3-flash | 3 | 3 | 0.00 | 1.00 | 1.00 | 0.00 | 1.0 | 0 | 0.0 |
| adaption | qwen4-35b-a3b | 3 | 0 | 0.86 | 0.78 | 1.00 | 0.67 | 2.0 | 6624 | 2406.0 |
| adaption | gemma-4-31b-it | 3 | 1 | 0.53 | 0.76 | 1.00 | 0.67 | 1.7 | 6069 | 7154.2 |
| adaption | qwen3.5-397b | 3 | 3 | 0.00 | 1.00 | 1.00 | 0.00 | 1.0 | 0 | 0.0 |

## Calls

Median and longest wait are per answer, with any repair included and time spent queueing for the rate limit left out. An answer stopped by the rate limit (429) was asked for again. Adaption bills in credits. Its price per credit isn't published, so the micro-USD figures above assume a high one (`ASSUMED_MICRO_USD_PER_CREDIT`).

| Adapter | Model | Answers | Calls | Median wait (s) | Longest (s) | Tokens in | Tokens out | Credits | Provider errors |
|---|---|---|---|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 4 | 5 | 19.4 | 20.0 | 10103 | 1506 | 0.00484 | 2 x adapter "adaption": request aborted (the caller's AbortSignal fired); 1 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | glm-5.3-flash | 3 | 4 | 20.0 | 20.0 | 0 | 0 | 0.00000 | 3 x adapter "adaption": request aborted (the caller's AbortSignal fired); 1 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | qwen4-35b-a3b | 6 | 8 | 2.2 | 3.8 | 31158 | 4003 | 0.00331 | 2 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | gemma-4-31b-it | 5 | 8 | 12.3 | 14.8 | 23782 | 11877 | 0.00618 | 3 x adapter "adaption": rate limited (429, rate_limit_exceeded); 1 x adapter "adaption": gemma-4-31b-it was cut off at max_tokens before finishing |
| adaption | qwen3.5-397b | 3 | 4 | 20.0 | 20.0 | 0 | 0 | 0.00000 | 3 x adapter "adaption": request aborted (the caller's AbortSignal fired); 1 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
