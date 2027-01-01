# Review loss protection before signing

A mover may show multiple liability options in one document. A freight rate
per pound is a transport price. A person reading about an option has still to
decide whether to select it with the carrier. These distinctions apply to
imported paperwork, manual entries and revisions.

## Using the comparison

Open **Compare loss protection** on the starting page or in Movers, including
while entering an offer. Switch between English and Spanish at the top.
Choose the route of the **whole shipment**, including later legs, then the
language on the document. This is useful without a move, an account, a PDF,
a name, a signed selection or a number.

1. Ask for a completed copy. Find the valuation choice and any required initials
   or signature. Read both sides, including any new page the mover supplies.
2. Ask what costs extra, how the deductible works, what declared value is
   required and which items need separate documentation. Ask who pays if a
   box packed by the owner arrives damaged.
3. Only for a per-article weight limit, try **one article**. Use the written
   limit in cents per pound and that article's weight in pounds. Ask how
   grouped articles and sealed cartons are treated. Leave the replacement
   field blank if the price is unknown.
4. For example, a written limit of 60 cents × 25 lb gives $15.00. A $700
   replacement costs $685 more. This comparison predicts neither a loss
   determination nor a settlement. The paper choice, contract, exclusions
   and actual damage still matter.
5. Close to clear the check. Review and acknowledge an estimate separately.
   Keep the actual signed record, a copy of the mover's inventory, photos and
   correspondence. Filing a claim is a separate step.

The source links open agency sites only on request. No part of this check
accepts or changes terms, calculates a premium, contacts a mover, creates
evidence, sets a claim price or marks a company as safe.

## Regulatory scope

Reviewed December 27, 2026. Recheck for the actual service, route and date.

* For a covered interstate household move, the
  [FMCSA liability guide](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/are-you-moving/liability-protection)
  describes Full Value Protection, remedies, deductibles, the signature
  required for Released Value, its 60-cent limit and special documentation
  for articles worth over $100 per pound. A different entered rate triggers
  a question. Homer does not determine that it is illegal.
* For moves wholly in Washington consult the
  [UTC household goods tariff index](https://www.utc.wa.gov/MovingCompanies)
  and [hiring guide](https://www.utc.wa.gov/hiring-mover). The
  [UTC sample estimate](https://www.utc.wa.gov/sample-estimate)
  and the general contract language of
  [Tariff 15-C effective January 2026](https://www.utc.wa.gov/sites/default/files/2026-01/TV-250890%20-%20Tariff%2015-C%20-%20Effective%2020260101.pdf#page=27)
  show different figures for Basic Value Protection. The tariff also has
  separate language for a small goods transportation and storage contract
  on printed pages 29-D and 29-E. Consult the UTC for the applicable terms.
  The Washington screen fills in **no rate** and describes the replacement
  alternatives without assuming a deductible amount.
* For another state use the
  [FMCSA local regulator guide](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/who-regulates-local-movers).
  Rental, loading-only, storage-only and international services need their own
  contract check. A pair of addresses alone does not establish jurisdiction.
* A nonbinding price flag gives no delivery ceiling. The
  [FMCSA estimate rules](https://www.fmcsa.dot.gov/protect-your-move/how-to/subpartD)
  describe conditions and exceptions. Use the separate delivery check
  for the narrower bill question.

## What is current

* The local reader can propose a labeled term in an editable form. The
  [agreement review](check-an-agreement.md) identifies conflicts and requires
  a separate acknowledgment of the exact terms. The optional online quote
  reader retains its proposed wording in a device-local review. Both
  TypeScript and Swift check the passage and surrounding language. Neither
  a matched keyword nor a verified span automatically confirms a valuation.
* `DocumentProjection.reviewedExtraction` withholds unconfirmed valuations,
  including earlier automatic readings. `QuoteReview` ties the correction
  to the event, original model run if available and the document projection.
  The write verifies the same active household and reading in one transaction.
  Changing to an unclear choice reopens the question. Another device can
  record a manual reading without an invented model. Editing the reading
  does not revise any offer already recorded.
* `QuoteShipment` uses one move snapshot. Keep a numbered carton once,
  exclude its packed contents from loose counts and omit a shipment volume
  ratio when sizing is incomplete. Overlapping memberships and unresolved
  estimates alongside numbered boxes block the count comparison. Partial
  matches contribute their actual matched quantity. A missing quantity on
  the quote counts as one named entry with an explicit note.
* The analysis event remains history. Generate the card, home prompts,
  comparison and draft from current facts. The comparison observes the
  move. A dated registration needs a matching company, identifiers,
  route and a check within 30 days. This is a product freshness choice.
  Specific household goods authority and actual custody always require a
  separate check. Migration 25 replays old system role confirmations without
  overlaying them on human quote facts. Replay preserves the events.
* A `QuoteLetter` rechecks the reading, assessment, inventory, registry,
  questions and draft inputs before committing a draft. When the person
  edits, only the template and edit marker are stored. The text in the
  composer remains subject to the access-code screen.

## Reproduce

`python3 scripts/protection-vectors.py` creates 259 examples, including 146
independent calculations with Python Decimal. JS and Swift use integers.
Enter one or two decimal places with either dot or comma and no thousands
separators. For a weight range both ends are required. Rates run from
1 to 10,000 cents per pound. Weight runs from 0.01 to 10,000 lb.
Replacement runs from $0.01 to $9,999,999.99. These are input limits only.
The maximum intermediate product is 10^12. Floor the lower bound and ceil
the upper to whole cents, then bound any positive difference from the
replacement price. An illustration above that price makes no promise of
replacement.

* `node kit/make-protection.mjs` generates the Swift words and link lists.
  `node --test kit/test/protection.test.mjs` checks those lists, both
  languages, the form, book isolation and arithmetic.
* Use `ProtectionReviewTests`, `CurrentQuoteTests`, the quote and message
  suites and `QuoteReviewStorageTests`. The latter checks migration, reversed
  replay, two households, two editors, removal, repeated identical readings,
  orphan proposals and edits made while drafting.
* Safari rehearsal at 320 × 600 exercised the warning, switching languages,
  the example, 25 to 25.55 lb, changing the route, and closing over a
  $1,987.54 unfinished quote. The protection field stayed empty. Save still
  required acknowledgment. Repeat with VoiceOver and the
  [simulator rehearsal](../testing/ios-rehearsal.md) on a host with
  CoreSimulator access. Automated logic and compilation cannot certify
  these interaction checks.
