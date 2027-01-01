# Eval report: extract_rental_reservation

| Adapter | Model | Cases | Failures | Avg score | Total cost (micro-USD) | Avg latency (ms) |
|---|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 9 | 0 | 0.97 | 18315 | 6861.3 |
| adaption | glm-5.3-flash | 9 | 4 | 0.43 | 4238 | 36110.4 |
| adaption | qwen4-35b-a3b | 9 | 2 | 0.71 | 6550 | 3435.9 |
| adaption | gemma-4-31b-it | 9 | 0 | 0.73 | 8906 | 7140.8 |
| adaption | glm-5.2 | 9 | 0 | 0.79 | 99693 | 7213.7 |
| adaption | qwen3.5-397b | 9 | 0 | 0.82 | 81458 | 14193.6 |


## Verification controls

Each example includes a reference answer, plausible wrong answers and synthetic details that must stay out of the provider request.

| Example | Supported fields | Wrong values blocked | Private strings omitted |
| --- | ---: | ---: | ---: |
| container-unknown-fees | 5 | 2 | 2 |
| fractional-labor | 6 | 3 | 1 |
| labor-crew | 7 | 3 | 3 |
| no-supported-fields | 0 | 3 | 6 |
| penske-heading | 8 | 3 | 1 |
| portable-box | 8 | 2 | 2 |
| rental-truck | 9 | 4 | 4 |
| unsupported | 1 | 4 | 6 |
| updated-trailer | 5 | 2 | 2 |
| **Total** | **49** | **26** | **27** |

The score checks both the value and the source. Correctly blank fields are excluded from the denominator. A completely unsupported document passes only with an empty proposal.

## Calls

Median and longest wait are per answer, with any repair included and time spent queueing for the rate limit left out. An answer stopped by the rate limit (429) was asked for again. Adaption bills in credits. Its price per credit isn't published, so the micro-USD figures above assume a high one (`ASSUMED_MICRO_USD_PER_CREDIT`).

| Adapter | Model | Answers | Calls | Median wait (s) | Longest (s) | Tokens in | Tokens out | Credits | Provider errors |
|---|---|---|---|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 9 | 11 | 7.7 | 11.0 | 22819 | 1925 | 0.00916 | 1 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | glm-5.3-flash | 9 | 15 | 42.4 | 60.0 | 17104 | 1651 | 0.00339 | 3 x adapter "adaption": rate limited (429, rate_limit_exceeded); 3 x adapter "adaption": request aborted (the caller's AbortSignal fired); 1 x adapter "adaption": provider error (502) |
| adaption | qwen4-35b-a3b | 9 | 20 | 1.9 | 13.4 | 32840 | 4527 | 0.00360 | 5 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | gemma-4-31b-it | 9 | 15 | 5.9 | 22.0 | 31393 | 4778 | 0.00445 | 1 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | glm-5.2 | 9 | 18 | 6.5 | 13.4 | 30020 | 3893 | 0.05916 | 4 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | qwen3.5-397b | 9 | 18 | 15.2 | 23.5 | 34908 | 6929 | 0.04346 | 2 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
