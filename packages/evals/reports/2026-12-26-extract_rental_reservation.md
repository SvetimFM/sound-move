**Scripted replay.** The fake adapter returns the reference answers. Its score tests the evaluation harness. Accuracy, pricing and latency for a live model remain unmeasured.

# Eval report: extract_rental_reservation

| Adapter | Model | Cases | Failures | Avg score | Total cost (micro-USD) | Avg latency (ms) |
|---|---|---|---|---|---|---|
| fake | smoke-1 | 9 | 0 | 1.00 | 900 | 5.0 |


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
