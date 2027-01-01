# Checking shipment weights at the truck

B1061–1104 start with the short time
a household may have to ask for a reweigh. Someone who has no document can
still ask a useful question. The worksheet does not calculate a charge,
decide which terms apply or determine whether a mover acted improperly.

## Two entry points

**Before setup** open public truck help or More moving tools. Public help
stays separate from the current move, including when reached over a private
form. The price-change topic gives a short question even when switching to
a worksheet would interrupt an edit. The guide includes this fallback in
its initial HTML. The interactive check requires JavaScript.

**In a move** open Truck or Money. The button beside an extra request in
Money or Issues can offer that request's recorded weight and the weight on
its own linked terms. The iPhone also provides it in Check the request.
No later selection fills either spot. Each figure requires a separate
action and a blank destination. A missing offer leaves that side empty.
A volume-only reading prompts a question about the written conversion.

## What to ask first

Choose the whole move and the written method of pricing. The default is
**Other or unsure**. Local pickup, distance between city centers, a mover's
registration, an estimated box weight and a dollar amount provide too little
information. The [federal scope](https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-375/subpart-A/section-375.101)
and [definitions](https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-375/subpart-A/section-375.103)
matter. Confirm individual shipper, carrier, shipment and contract coverage
with the regulator when in doubt.

| Reported situation | First question |
| --- | --- |
| Unknown, rental, binding terms, another state or a local hourly move | How was the price determined, and what records, options and costs apply? |
| Covered interstate move by truck, nonbinding estimate dependent on weight, waiting for one or both billing figures | When will I receive the billing weight and total charges? Where and when can I observe the weighing? |
| Same service, weighed at origin with tare first, both figures disclosed and unloading has yet to begin | If the household wants to request a reweigh, speak to the carrier immediately and ask to observe it. Confirm timing again at review. |
| Destination, platform, other or unknown method | Ask about procedure and records. The origin-specific request stays unavailable. |
| Covered Washington move of 56 miles or more by weight, before delivery | Ask in writing about scale fees and additional charges before deciding. This question authorizes no fee or service. |
| Unloading has begun, delivery is over or the check already has a second weight | Ask for tickets, the itemization, how the billed weight was chosen and how any adjustments were calculated. |

The [federal reweigh rule](https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-375/subpart-E/section-375.517)
ties that demand to the origin method, billing disclosure and timing.
The [FMCSA consumer guide](https://www.fmcsa.dot.gov/protect-your-move/how-to/subpartE)
explains that the carrier cannot charge for this reweigh and uses the new
weight, even if higher. The numerical comparison shows both weights.
Entering a number never changes the selections about timing or disclosure.

For the federal check, see [49 CFR 375.507–519](https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-375/subpart-E).
Check the certified scale, matched gross and tare conditions, weighing
method, observation and waiver details, signed tickets and copies with the
bill. A small shipment may have a single measured net. Confirm equipment
and other shipments on the vehicle, including a separately weighed trailer
or container. Collect-on-delivery advance notice depends on an explicit
request and a way to reach the shipper. [Section 375.521](https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-375/subpart-E/section-375.521)
sets out the excluded days and exceptions for back weighing and certain
agreements. Homer takes no contact information, computes no waiting period
and never generates a waiver.

For Washington, start with the [UTC moving guide](https://www.utc.wa.gov/MovingGuide)
and verify official mileage. For 55 miles or less check the hourly terms.
The dated 2026 Tariff 15-C [item 115](https://www.utc.wa.gov/sites/default/files/2026-06/TV-250890%20-%20Tariff%2015-C%20-%20Effective%2020260101.pdf#page=42)
covers weighing, possible alternatives, supporting records and adjustments.
[Item 180](https://www.utc.wa.gov/sites/default/files/2026-06/TV-250890%20-%20Tariff%2015-C%20-%20Effective%2020260101.pdf#page=48)
puts the scale cost on the customer and requires advance cost information
and a receipt copy. There can be another charge. The [December 23 rate
order](https://www.utc.wa.gov/casedocket/2026/261001/orders) and the
[UTC updates and supplements](https://www.utc.wa.gov/MovingCompanies)
are linked separately. Review date December 28, 2026. Recheck for the
shipment date. The worksheet contains no fee schedule.

## Reproducing the arithmetic

Subtract the matching tare from the gross even if tare was obtained last.
When someone has only a reported net, show its origin and flag the missing
subtraction. Match the full shipment, units and conditions before comparing.
The first and second weighings never borrow fields from each other. Every
edit cancels the check of matching conditions.

| Record | Pounds | What a valid comparison shows |
| --- | ---: | --- |
| Gross with this shipment | 13,120 | First vehicle reading |
| Tare without it | 8,150 | First calculated net 4,970 |
| Net printed on the ticket | 5,970 | Printed minus calculated +1,000 |
| Offer | 4,250 | First net minus offer +720 |
| Bill or extra request | 5,970 | Billed minus first +1,000 |
| Reweigh, 13,160.10 gross and 8,140.11 tare | 5,019.99 | Second minus first +49.99 |
| Same bill after the second reading | 5,970 | Billed minus second +950.01 |

The repeated 1,000 is one discrepancy viewed against two documents.
Do not add the rows. A printed arithmetic difference gets the first
question, followed in priority by a billed difference, the second weighing
and the offer. A match says only that the arithmetic agrees.

Entry accepts positive hundredths through 2,000,000 lb. Use US notation in
both languages. No rounding, exponent, sign, currency, rate, unit inference
or swapping values. Strings become exact integers at the input boundary.
Existing recorded numbers must round-trip at the same precision.

## Privacy and storage

- The ticket reader accepts a short selection from **one** ticket. Use one
  gross, tare or net label per line with an explicit pound unit. It accepts
  English and Spanish text up to 4,096 UTF-16 units and 60 lines. It rejects
  ambiguous weight rows, competing units, duplicate labels and hidden
  controls. It cannot authenticate a ticket or detect every OCR error,
  mixed shipment or unlabeled change of document. Check the originals.
- The iPhone uses the system paste action. In the guide the textarea is
  temporary. Reading it clears the text even when recognition fails.
  The parser returns only labeled quantities. Every candidate is unchecked
  on arrival. Applying one takes a separate action. Keep any photographs
  and paperwork independently. Homer does not control copies left on the
  operating system clipboard.
- The first question has words only. From a result, opt in to the checked
  summary. Changing language, choices or figures invalidates approval.
  The weight form never chooses a recipient. In the guide, copy and print
  require a visible reviewed question. The worksheet and private note
  stay out of its print view. A question in another app, a screenshot
  or a printout is beyond Homer's control.
- A saved note is a separate choice. It contains figures, arithmetic and
  standard labels. There is no free-text import, ticket attachment, payee,
  approval of service, change to an offer or money record, payment, claim,
  automatic report or new event type. Existing history, exports, deletion
  and household sharing rules apply. Removing the source later does not
  remove the note. Remove it separately if necessary. Previous exports
  can retain it.
- The phone compares the active owner, move, route revision, selected plan,
  phase, journal identities and linked measurements at handoff. A new sync
  receipt alone leaves a review usable. Saving rechecks within the SQLite
  transaction, uses one command ID per review and verifies the resulting
  paperwork entry. A deleted note cannot be recreated by a retry.
- The guide compares the active book and relevant saved fields, then
  validates a replacement copy with exactly one new journal entry. A full
  journal keeps the preview open. Download a fresh copy after saving.
  Neither client sends the worksheet to a server or uses a model.
  External links open only on request.

## Verification and maintenance

Edit `kit/src/weightwords.mjs` for shared prompts, links, notation and
parser patterns. Run `node kit/make-weight.mjs` to refresh the typed
Swift vocabulary. Keep the examples in
[`weight-check.json`](../../schemas/vectors/weight-check.json) independent.
Code changes to the arithmetic or decision order belong in both
`weight.mjs` and `WeightComparison.swift`.

| Area | Executable checks |
| --- | --- |
| Timing, route, exact question and matching arithmetic | `kit/test/weight.test.mjs`, `WeightComparisonTests`, including 12,000 guide trials against a BigInt calculation and 2,500 native cases |
| Temporary reading, stale review, charge links, history | `kit/test/weightflow.test.mjs`, `WeightSessionTests`, `WeightStoreTests` |
| Browser save to iPhone | `seattle-weight.json` regenerated by the guide test with only a fixed clock and ID. Swift imports it twice. The Spanish arithmetic remains a single paperwork entry. |
| Shipped guide, print, approval and public help | `kit/test/bundle.test.mjs`, `kit/test/urgent.test.mjs` |
| iPhone rehearsal | `testWeightQuestionInSpanishWhenStorageIsUnavailable`, `testExtraChargeLeavesVolumeAloneAndSavesOnlyTheReviewedTicketMath` |

Safari offline rehearsal on December 28 covered the first comparison and
Spanish correction at 320 × 600, Washington cost inquiry at 375 × 820,
and a volume-only request with two reported nets, save and removal at
1024 × 840. These were narrow desktop Safari frames. Rehearse on a phone
with the keyboard, large text, VoiceOver, denied paste, split view on iPad,
backgrounding, native share cancellation, storage locked and concurrent
edits from another device before signed distribution. Use fictional records.
