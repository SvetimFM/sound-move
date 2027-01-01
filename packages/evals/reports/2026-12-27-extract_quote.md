# Quote extraction

**Scripted replay.** The fake adapter reads the reference fields and supplies no citations. The score checks the evaluation code. Costs and times are simulated for these rows. Live model accuracy is unmeasured.

The six fields include the complete pickup and delivery windows. Each needs both endpoints and the right flexibility. The price tolerance for the field score is $5. Supported totals require the exact USD price and a verified citation. The denominator includes failures. Citation accuracy covers only supplied citations.

| Adapter | Model | Cases | Failures | Field score | Verified / cited | Citation accuracy | Supported / priced | Incorrect verified totals | Cost (micro-USD) | Mean latency (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| fake | smoke-1 | 22 | 0 | 1.00 | 0 / 0 | Unmeasured | 0 / 18 | 0 | 2200 | 5.0 |

## Pickup and delivery

Each reference stop counts once, including failures. Support requires a correct answer and a verified citation. Unexpected windows are proposals for an absent stop, even when held for review.

| Adapter | Model | Exact / stated | Supported / stated | Incorrect verified | Unexpected |
|---|---|---|---|---|---|
| fake | smoke-1 | 40 / 40 | 0 / 40 | 0 | 0 |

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
