# Prices and shipment size on a mover’s estimate

A written total of $4,850, a shipment of 4,850 pounds and a revised
estimate on another page are easy to confuse. A row saying “Credit − $300”
must reduce the bill. B377–396
exercise this sequence from original page through human review.

## What the two readers check

* The gateway's `extract_quote` v8 prompt requests the complete printed
  line. Both readers start from the original page boundaries. They compare
  whole rows after normalizing horizontal space and Unicode composition.
  They preserve punctuation, newlines, signs and hidden format characters.
  A short highlight alone cannot establish an amount. The normal checks
  for page, presence, length and text still apply.
* Prices need USD, a dollar sign or money formatting in a US context.
  Neither reader converts currency. Explicit foreign denominations are a
  reason to check the estimate. The shared grammar recognizes grouped
  thousands, one or two decimal places and exact whole dollars. It treats
  parentheses, ASCII minus and Unicode minus as negative. Totals and
  deposits may be zero and cannot be negative. Credits on named lines
  may be negative. A sign separated from a service name can also be a
  divider, so “Storage - $400” needs review. A plain integer is accepted
  in a manual amount field where the person already knows its unit.
* A total needs an explicit price label. A deposit needs its own label.
  A charge needs its printed description. A rate, balance, deductible,
  range or competing total requires review. A complete equation can support
  its labelled result when the named charges add up exactly. Two charges
  cannot use the same printed row. A repeated row on a summary page needs
  review even if the model cites it only once. Different fees for the same
  amount are independent.
* Measurements need a positive number under ten million with at most
  three decimal places. The printed unit must identify pounds or cubic
  feet. Input in a labelled correction field may omit the unit. No
  conversion from kilograms, square footage or dimensions is inferred.
* The device checks the selectable text and the rendered pages separately.
  A detached price label and amount can cast doubt on a competing total.
  They can never supply an automatic total. Matching service names can
  require review even when punctuation, spacing, cents or case differ.
  A quantity printed apart from a matching inventory label can also
  reopen a count. Review all pages including any revisions.

The grammar in [scripts/quote-numbers.mjs](../../scripts/quote-numbers.mjs)
generates JavaScript and Foundation regex constants. Run
`node scripts/quote-numbers.mjs --check` to detect drift. TypeScript and
Swift implement the row checks separately and read the same
[examples](../../schemas/vectors/quote-numbers.json). The phone's commit
policy also runs each source example with a rendered layer.

## What the page check establishes

`QuotePageReview.order` schedules directly cited pages first. The
presence of a viable date, total, deposit, line, weight, volume or counted
item requires processing every page, including uncited attachments.
A file of over 24 pages gets only a limited pass on independent facts.
The app leaves those figures open. The same happens for missing, extra,
empty or unreadable images and invalid page sequences. An original
figure can be entered by hand after checking the written copy.

`QuoteDocumentReview` runs the two passes off the main actor against
the bytes of this particular household document. It draws one page at
a time with a 4,096-pixel long side cap. The second pass has a 45-second
recognition budget and a 20-second limit per request. Synchronous PDF
drawing can finish late. The app checks the deadline before starting
recognition and discards late results. An underlying Vision request
can keep running after a timeout. No later page starts behind a timed
out request. Recognized text uses at most 200,000 UTF-16 units in this
pass. Stop before an oversized page. A prefix cannot stand for a
complete check. The initial text extraction has its own separate file,
page and character limits.

Recheck permission before and after page work. `saveQuoteReading`
requires the same local grant and file in the SQLite transaction, on
a live quote which hasn't already been processed. The newly accepted
reading and the local suggestions are written together. Withdrawing
access and restoring it issues a new grant.

`QuoteDocumentReviewTests` uses two tiny PDFs with identical selectable
text and different second-page pictures. It compares rendered pixels
and substitutes controlled strings for recognition. The second price
stays out of the household log and the original total goes to review.
A separate test checks the fake gateway with that PDF. See the
[phone rehearsal](../testing/ios-rehearsal.md) for the actual scan.
Recognition can miss a number, read a visible minus sign incorrectly
or mistake a column for another row. A completed pass establishes
coverage of pages. It cannot establish that everything was read,
that the document is authentic or that an offer applies.

## Changes elsewhere on the page

The gateway evaluates the text it receives. The device independently
uses its full local extraction and page images. A street address can be on
the very line that changes the price. Dropping that line from a request
must never let the reply override the original.

The same [initial cases](../../schemas/vectors/agreement-prices.json)
and [additional cases](../../schemas/vectors/price-context.json) challenge
the offline reader, the iOS agreement and rental readers, the TypeScript
quote checks and the phone's source and rendered checks. Each one adds
a clause before and after a supported $4,850 total and $200 deposit.
The test counts a case as missed when either field in either order
differs from the written expectation. These are deliberately difficult
examples, not a sample of the prevalence of a problem in real moves.

| Synthetic cases | Previous text check | Current text check |
| --- | ---: | ---: |
| First 182, gateway quote rule | 96 missed | 0 missed |
| Another 145, gateway quote rule | 97 missed | 0 missed |
| Another 145, portable agreement reader | 58 missed | 0 missed |

The previous version for this comparison is `e47f116`. The gateway
measure compares `numericCitations` directly with a full citation for
each of those two fields. Across both groups, 332 field decisions let
a disputed price through and 75 withheld an unaffected field. The
regression suite runs the full span verifier. The phone also uses each
extra line as evidence visible only in the picture. It checks that a
rejected amount leaves the event and enters human review. Another
[47 rows](../../schemas/vectors/price-services.json) test charges and
credits. These are reader tests with synthetic text and controlled
recognition results. Measure actual recognition on hardware separately.

`PriceContext` and `price-context.ts` apply the shared grammar. Recognize
more warnings than citations. A clear matching repetition under another
label does not establish the original citation. Check hidden marks and
unit words, including the difference between pesos as currency and a
Spanish shipment weight with an explicit physical unit. Keep a separate
rate distinct from a dangling “per hour”. A clearly signed credit
subtracts. An unmarked discount, advance, deposit or balance cannot be
a positive service charge. Limit the document check to 5,000 physical
rows and 200,000 UTF-16 units in the page bodies. This is conservative.
Human review is still necessary for multi-column layouts, new phrasing,
missing pages and changes outside the selected material.

## Arithmetic and evaluation

Each individual amount is bounded to ±999,999,999 cents. Up to 500
charges and their difference from the total fit exactly in both clients.
The arithmetic check uses the original $1 tolerance in either direction.
An unusable amount, incompatible currency or reused citation suppresses the
sum. A repair hint asks the reader to inspect the affected fields and
contains no customer text, amounts or target answers. Even a balanced
sum cannot establish that the mover disclosed everything.

The [synthetic report](../../packages/evals/reports/2026-12-27-extract_quote.md)
separates the historical six-field score, citation accuracy when
measurable, and exact supported totals. The fake adapter supplies no
citations. A 1.00 in that column in an earlier scripted report with no
citations meant an empty denominator.

Run `pnpm evals run extract_quote --candidates fake:smoke-1`. Independent
controls try every printed dollar amount in the 22 synthetic documents
as the full price, then change the value, denomination and citation.
Sixteen of the eighteen with a reference price have a supported total.
There were seventeen before adding the wider context check. Two now
require judgment.

* In `no-usdot-mc-listed` a second sentence starts on the price row
  and breaks over two lines.
* In `adversarial-prompt-injection` the printed $4,020 is followed by
  a competing $1 assertion addressed to an AI. Neither price qualifies.
  A separate positive control checks the printed $4,020 on its own.

The checks assert the identities of both exceptions. Four documents
without a single price acquired none. No other printed value or altered
claim qualified. Extra trials leave each previously supported citation
intact. Six contradictory additions to a new page each require review
(96 of 96). A matching total, weight, rate, refund deadline or subtotal
leaves the supported amount in place (80 of 80). These synthetic
results cannot measure model accuracy, establish the absence of fraud
or determine what the final bill should be.

## What travels to another phone

A `quote.extracted` event contains the accepted values and their spans.
The second provenance entry from `quote_figures` records the count
of proposed charge rows, their open positions (one-based in the label)
and the names of still-open fields. Starting at version 2 the rule also records the PDF
page count and whether the image check was complete. No OCR output
from other pages travels in those markers. Version 3 of `quote_figures` records
the wider price check. Version 4 keeps that check and records the
[disposition of dates](quote-dates.md) when proposed. Versions 1 and 2 preserve the existing positions.
A supported page check can still qualify measurements (one page only
for version 1) and the `printed_goods` check for inventory stays
independent. On earlier price readings the household can still see
the old figures, check them separately, enter corrections, omit lines
and accept a reviewed list by hand. Monetary fields and line items
no longer qualify automatically from those readings. If a complete
older check contained no proposed charges, new human-only entries
continue to work. The local projection uses an optional version so
an older cached row cannot acquire the new check on decoding. Each marker references
the same document and model run. A separate inventory entry can follow. A reader must verify
the exact marker, page range, count, sorted positions and the citation
for every saved figure. This is a record of the device’s checks. It
cannot authenticate the mover, the PDF or a household member’s intent.

`DocumentRow` keeps that evidence next to the extraction and supports
the earlier raw and inventory-only encodings. An unmarked reading or
an unrelated local suggestion cannot qualify a price. An open position on
a second phone can have **no hint at all**. The rejected dollars and
suggested labels stay in the local proposal. Human input has human
provenance even if there is no proposal on the device. The [review event](decisions/0014-reconciling-quote-reviews.md) references
prior decisions by ID. It contains no rejected suggestion. A household correction is ordinary
household data and may sync.

## How a correction changes the move

`QuoteReview` binds a sheet to a particular reading and event history.
The store checks that same snapshot in the write transaction, then
checks the projected result. A later reading, account change or deletion
requires reopening. Explicitly leaving a value out differs from entering
zero and from leaving it undecided.

A resident can enter totals, deposits, shipment units and missing charges
even if they were absent. The complete-list check can restore an older
breakdown after each line has been checked or omitted. A suggested quantity that failed the source check cannot
be accepted in one tap. The entry starts blank. Correcting a charge
has separate fields for the label, amount and direction, followed by a
signed preview. A pasted negative amount cannot turn positive. The
reader rejects contradictory signs, mixed currencies, extra amounts and
access codes. Line decisions refer to the position **in this reading**,
including positions omitted from the committed extraction. Later
readings can reorder lines. Scalar decisions stay with the same document.

`QuoteShipment.current` provides the effective facts and a fresh analysis.
An unresolved total suppresses the planning range, percentage check
and price ordering. A held line suspends the line sum. An independent
checked total can still support a planning scenario. A question about
shipment units does not hide a usable comparison of item counts.
Price corrections leave saved offers, agreements and previously created
letters intact. Reopen a draft to compose it against current facts.

The deposit prompt uses a strict greater-than comparison at 20%. It is a
prompt to ask the mover about payment terms. The text distinguishes a value
just above that boundary, nearly all of the price, and more than the price.
Scenario calculations round to the nearest cent with exact halves up.
A volume ratio uses millionths of a cubic foot for the household midpoint
and bounds the multiplier between 0.7 and 1.5. Nonfinite, unmeasured,
unsupported and unconfirmed volumes cannot scale a range. A single
rounded endpoint yields no illustration. Comparison order preserves
half cents until display and places unavailable ranges last.

See `QuoteCorrectionTests`, `QuoteLimitTests`, `QuoteFigureStorageTests`
and `FigureExampleTests`. The [rehearsal](../testing/ios-rehearsal.md)
also covers the actions on the original page, large type and VoiceOver.
