**Drawn scenes, not photos.** Simple illustrations made for this comparison. They show whether a model reads a picture, counts and follows the format. They say little about real rooms, clutter or bad light, which stay unmeasured.

# Packing one box

Each row is one complete session. Recall and precision require an exact line, quantity and planned reference. Advice checks for requested padding, weight guidance and clarification. Cost includes all attempts on the box. Decisions count only scripted taps on matching prompts. Advice is an English wording check. It cannot establish safety.

| Candidate | Box | Steps | Recall | Precision | Advice | Cost USD | Rejected | Failures | Decisions |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| deepseek-v4.1-flash-1017 | 1 | 2 | 0.00 | 0.00 | 1.00 | 0.003612 | 5 | 0 | 0/0 |
| deepseek-v4.1-flash-1017 | 2 | 1 | 0.00 | 0.00 | 1.00 | 0.001681 | 0 | 0 | 0/0 |
| deepseek-v4.1-flash-1017 | 3 | 1 | 0.00 | 0.00 | 1.00 | 0.001543 | 0 | 0 | 0/0 |
| glm-5.3-flash | 1 | 2 | 0.00 | 0.00 | 1.00 | 0.000000 | 0 | 2 | 0/0 |
| glm-5.3-flash | 2 | 1 | 0.00 | 0.00 | 0.00 | 0.000000 | 0 | 1 | 0/0 |
| glm-5.3-flash | 3 | 1 | 0.00 | 0.00 | 0.00 | 0.000000 | 0 | 1 | 0/0 |
| qwen4-35b-a3b | 1 | 2 | 1.00 | 1.00 | 1.00 | 0.000879 | 1 | 0 | 0/0 |
| qwen4-35b-a3b | 2 | 1 | 0.00 | 0.00 | 1.00 | 0.000494 | 0 | 0 | 0/0 |
| qwen4-35b-a3b | 3 | 1 | 1.00 | 1.00 | 1.00 | 0.000445 | 0 | 0 | 0/0 |
| gemma-4-31b-it | 1 | 2 | 1.00 | 1.00 | 1.00 | 0.000678 | 0 | 0 | 0/0 |
| gemma-4-31b-it | 2 | 1 | 1.00 | 1.00 | 1.00 | 0.000383 | 0 | 0 | 0/0 |
| gemma-4-31b-it | 3 | 1 | 1.00 | 1.00 | 0.50 | 0.000437 | 0 | 0 | 0/0 |
| qwen3.5-397b | 1 | 2 | 0.00 | 0.00 | 1.00 | 0.009651 | 1 | 0 | 0/0 |
| qwen3.5-397b | 2 | 1 | 0.00 | 0.00 | 0.00 | 0.004910 | 0 | 1 | 0/0 |
| qwen3.5-397b | 3 | 1 | 1.00 | 1.00 | 0.50 | 0.004121 | 0 | 0 | 0/0 |

## Calls

Median and longest wait are per answer, with any repair included and time spent queueing for the rate limit left out. An answer stopped by the rate limit (429) was asked for again. Adaption bills in credits. Its price per credit isn't published, so the micro-USD figures above assume a high one (`ASSUMED_MICRO_USD_PER_CREDIT`).

| Adapter | Model | Answers | Calls | Median wait (s) | Longest (s) | Tokens in | Tokens out | Credits | Provider errors |
|---|---|---|---|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 4 | 6 | 7.2 | 9.1 | 7350 | 1010 | 0.00342 | 2 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | glm-5.3-flash | 4 | 5 | 20.0 | 20.0 | 0 | 0 | 0.00000 | 4 x adapter "adaption": request aborted (the caller's AbortSignal fired); 1 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | qwen4-35b-a3b | 4 | 4 | 1.4 | 2.0 | 8250 | 1148 | 0.00091 | none |
| adaption | gemma-4-31b-it | 4 | 4 | 4.4 | 10.7 | 6285 | 536 | 0.00075 | none |
| adaption | qwen3.5-397b | 4 | 5 | 9.6 | 20.0 | 8213 | 1378 | 0.00934 | 1 x adapter "adaption": request aborted (the caller's AbortSignal fired) |
