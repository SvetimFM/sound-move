# Reading an hourly charge

## The same 61 minutes can produce three different numbers

A Seattle resident sees a single $180 crew rate, a 60-minute minimum, 61
minutes of work and no additional billed travel. A bill shows $225 for the
crew. Before comparing it, check the written time rule.

| Entered method | Time used | Calculation |
| --- | ---: | ---: |
| Nearest 15 minutes | 60 min | $180 × 60 ÷ 60 = $180 |
| By the minute | 61 min | $180 × 61 ÷ 60 = $183 |
| Explicit round-up in 15-minute increments | 75 min | $180 × 75 ÷ 60 = $225 |

These are three illustrations of the same work. Ask the mover to show the
time entries, travel, interruptions, applicable minimum and recording method
before interpreting a difference. Keep labor, equipment, overtime and receipts
separate. A rule selected here cannot tell a resident whether a bill is lawful.

## Washington sources checked on December 27, 2026

* [Washington UTC’s consumer guide](https://www.utc.wa.gov/MovingGuide)
  distinguishes a household-goods move of 55 miles or less within Washington
  from a 56-mile or longer one priced using weight and distance. Confirm the
  entire route, service and mileage basis. Rental, packing and labor-only
  contracts need their own terms.
* [Tariff 15-C, Item 230, page 50](https://www.utc.wa.gov/sites/default/files/2026-01/Tariff%2015-C%20TV-250890.pdf#page=65)
  in the January 2026 edition describes nearest-quarter recording, an alternate
  by-the-minute filing and several minimums. One hour in regular hours and
  four hours for customer-requested work outside them are standard examples.
  Exceptions and alternate minimums matter. Ask which terms apply on the service
  date, who requested the schedule and whether the carrier filed an alternate.
  See [UTC’s carrier page and forms](https://www.utc.wa.gov/MovingCompanies).
* [Item 230 continued, page 51](https://www.utc.wa.gov/sites/default/files/2026-01/Tariff%2015-C%20TV-250890.pdf#page=66)
  covers recording interruptions on the bill of lading and excluding carrier
  personnel breaks and delays. Confirm which intervals were excluded, how
  travel to and from the job was handled and how any shared trip was divided.
  The time visible at a home may cover only part of a job.
* [Item 240, page 52](https://www.utc.wa.gov/sites/default/files/2026-01/TV-250890%20-%20Tariff%2015-C%20-%20Effective%2020260101.pdf#page=67)
  addresses overtime, including a written estimate, a customer request and
  prior written consent. A late finish alone cannot determine a surcharge.
* Prices change. The [fuel filing](https://www.utc.wa.gov/casedocket/2026/260270)
  and [December adjustment docket](https://www.utc.wa.gov/casedocket/2026/261001/docsets)
  are reasons to verify the current tariff and supplements directly with UTC.
  The page links above identify a dated reference. The calculator hardcodes
  no public rates, fuel factors, maximums, overtime eligibility or minimums.

## Data and review

Both entry points require an explicit time choice for a new hourly line.
`CostLineInput` and `prices.mjs` keep the unit separate from the rule.
Changing the rule clears the increment and prior result. Changing the billing
unit clears the amounts and quantities. A quick calculation creates no record.
For a saved option, opening the editor cannot itself reapprove a rate. Editing
a line reopens its cost area and comparison.

The existing `MoveCostLine` fields remain sufficient.

| Wire basis | Workers | Increment | Meaning |
| --- | --- | --- | --- |
| `crew_time` | null | 1 | Combined crew, exact minutes |
| `worker_time` | 1–100 | 1 | Equal per-person rate, exact minutes |
| `crew_time`, `worker_time` | As above | 2–1,440 | Explicit round-up, as in earlier saved moves |
| `crew_quarter`, `worker_quarter` | As above | 15 | Round to nearest quarter of an hour |

Old entries retain their prices. Readers predating the new enum values need
an update to interpret an option with nearest-quarter lines. They must never
reinterpret such a value as round-up. A file can contain earlier timed rows
alongside either new row. Recheck an imported option before comparing it.

One shift combines work minutes with **additional** travel once at each end
of the range. At 67 and 68 whole minutes the nearest choices are 60 and 75.
Apply the stated minimum afterwards, including a non-quarter floor for a
nearest-quarter row. A custom round-up uses a whole multiple for its minimum.
A computed lower duration of zero requires clarification. Changing crews,
rates, separate trip prices, breaks and overtime require an itemized review.
Do not split a shift in a way that adds the same minimum repeatedly.

For a crew use one rate. For a per-worker line multiply only by the count of
workers at that rate for those minutes. `CostCalculation` and `rates.mjs` keep
fractional cents through the subtotal. A lower amount rounds down and a higher
one rounds up at the end.

## Reproduction

```sh
python3 scripts/hour-vectors.py
node --test kit/test/hourly.test.mjs kit/test/rates.test.mjs kit/test/bundle.test.mjs
swift test --package-path ios/Packages/HomerDomain --filter CostCalculationTests
swift test --package-path ios/Packages/HomerData --filter SeattlePlannerTests
```

The [127 examples](../../schemas/vectors/hourly-recording.json) use Python
fractions independently from both implementations. A [second file](../../schemas/vectors/seattle-hourly.json)
uses actual guide edits to a six-line rental worksheet. Import keeps the
$55.37 per-person and $180 crew entries. Rechecking the underlying prices
yields a $637.36–$985.35 subtotal with no new payment or booking.
