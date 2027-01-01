# Quote extraction

The six fields include the complete pickup and delivery windows. Each needs both endpoints and the right flexibility. The price tolerance for the field score is $5. Supported totals require the exact USD price and a verified citation. The denominator includes failures. Citation accuracy covers only supplied citations.

| Adapter | Model | Cases | Failures | Field score | Verified / cited | Citation accuracy | Supported / priced | Incorrect verified totals | Cost (micro-USD) | Mean latency (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 22 | 0 | 0.97 | 215 / 249 | 0.86 | 16 / 18 | 0 | 150464 | 19036.8 |
| adaption | glm-5.3-flash | 22 | 16 | 0.27 | 38 / 40 | 0.95 | 3 / 18 | 0 | 11020 | 73459.8 |
| adaption | qwen4-35b-a3b | 22 | 0 | 0.97 | 215 / 247 | 0.87 | 16 / 18 | 0 | 36542 | 2953.2 |
| adaption | gemma-4-31b-it | 22 | 0 | 0.96 | 210 / 236 | 0.89 | 16 / 18 | 0 | 49500 | 10647.8 |
| adaption | glm-5.2 | 22 | 0 | 0.97 | 219 / 253 | 0.87 | 16 / 18 | 0 | 715046 | 19735.8 |
| adaption | qwen3.5-397b | 22 | 0 | 0.97 | 218 / 259 | 0.84 | 16 / 18 | 0 | 449464 | 34875.9 |

## Pickup and delivery

Each reference stop counts once, including failures. Support requires a correct answer and a verified citation. Unexpected windows are proposals for an absent stop, even when held for review.

| Adapter | Model | Exact / stated | Supported / stated | Incorrect verified | Unexpected |
|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 40 / 40 | 35 / 40 | 0 | 0 |
| adaption | glm-5.3-flash | 8 / 40 | 8 / 40 | 0 | 0 |
| adaption | qwen4-35b-a3b | 40 / 40 | 35 / 40 | 0 | 0 |
| adaption | gemma-4-31b-it | 40 / 40 | 35 / 40 | 0 | 0 |
| adaption | glm-5.2 | 40 / 40 | 35 / 40 | 0 | 0 |
| adaption | qwen3.5-397b | 40 / 40 | 35 / 40 | 0 | 0 |

## Independent price checks

Tried 70 printed dollar amounts as full move prices across 22 synthetic documents. Each trial used its complete printed row.

- 16 of 18 single-price documents had a row supporting the exact USD total. 2 needed human review.
- 0 of 4 documents without a single total acquired a price.
- 0 of 45 other printed dollar values passed as a total.
- 0 of 210 altered claims passed. The checks added a cent, substituted CAD or kept only the dollar expression.
- 0 of 96 previously supported totals survived a conflicting price, changed currency or withdrawal on a new page.
- 0 of 80 previously supported totals were lost when the new page carried a matching price or an unrelated detail.

## Independent pickup and delivery checks

- 35 of 40 hand-labeled stops had a supporting row in the original document. 5 still needed review.
- 0 of 4 missing stops accepted a proposed day.
- 0 of 240 altered claims passed after changing an endpoint, flexibility, page, label or stop.
- 0 of 175 supported stops survived a change, cancellation or uncertainty on another page.
- 0 of 140 supported stops were lost when the new page repeated the line or addressed another fact.

These checks exercise the text verifier. They measure neither model accuracy nor recognition of scanned pages.

## Calls

Median and longest wait are per answer, with any repair included and time spent queueing for the rate limit left out. An answer stopped by the rate limit (429) was asked for again. Adaption bills in credits. Its price per credit isn't published, so the micro-USD figures above assume a high one (`ASSUMED_MICRO_USD_PER_CREDIT`).

| Adapter | Model | Answers | Calls | Median wait (s) | Longest (s) | Tokens in | Tokens out | Credits | Provider errors |
|---|---|---|---|---|---|---|---|---|---|
| adaption | deepseek-v4.1-flash-1017 | 22 | 46 | 20.5 | 37.7 | 189787 | 20034 | 0.08099 | 7 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | glm-5.3-flash | 22 | 41 | 120.0 | 120.2 | 82549 | 10587 | 0.01768 | 16 x adapter "adaption": request aborted (the caller's AbortSignal fired); 7 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | qwen4-35b-a3b | 22 | 42 | 3.1 | 5.6 | 168721 | 22605 | 0.01827 | 6 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | gemma-4-31b-it | 22 | 56 | 10.5 | 19.2 | 201543 | 37072 | 0.03076 | 14 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | glm-5.2 | 22 | 52 | 19.4 | 33.5 | 189381 | 28091 | 0.38874 | 11 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
| adaption | qwen3.5-397b | 22 | 63 | 34.8 | 82.5 | 210511 | 42901 | 0.26594 | 18 x adapter "adaption": rate limited (429, rate_limit_exceeded) |
