# Checking a new agreement

People often need to make a decision while a mover is waiting. The comparison starts
with an earlier version chosen by the resident. Two quotes can have the same company,
date and price. The list number helps the reader distinguish them today. The underlying
link uses the earlier entry’s permanent ID, independent of its list position.

## Read

On iOS choose **Movers & agreements**, open the earlier offer and tap **Check a new
agreement**. A selected PDF is stored as a separate document on that move and may sync.
A new selection uses a bounded file read. Reopening a saved PDF verifies the stored
bytes. PDFKit and the device’s text recognizer supply page text. The document library
also opens the reader. This path has no dependency on an online provider. A resident
can opt into the separate online quote feature from the document library.

Pasted text works both on iOS and in the [single-file guide](../../kit/README.md).
The guide has no PDF reader. It accepts a plain selection and discards the full body
after parsing. Omit sensitive details. The system clipboard and browser are outside
Homer’s control. Both readers support US dates or ISO calendar days, explicit USD
amounts, English labels and selected month forms. They leave blank, unsupported or
contradictory lines open. Five candidates per field is the ceiling. Another candidate
forces review. A pasted body over 200,000 UTF-8 bytes is rejected as a whole.
Neither reader fills a missing field from the earlier offer. A separate manual
revision starts with the current values and says so.

[paperwork.mjs](../../kit/src/paperwork.mjs) owns the vocabulary, month expressions
and common questions. Regenerate the Swift constants with `node kit/make-paperwork.mjs`.
The readers share [75 examples and 20 comparisons](../../schemas/vectors/agreement-terms.json).
A passage about a shuttle may say the fee is waived. The topic index never establishes
a fee, a deadline or an obligation. It displays up to three short examples per topic.
Long or potentially sensitive passages can be withheld. Review the whole original.

## Check schedule changes too

Before a proposed pickup, delivery or last day to cancel reaches the form,
look for a [correction elsewhere in the selection](date-change.md#a-correction-outside-the-labeled-line).
A private line can still change the meaning of a public date. Open the
indicated page or compare both lines. Enter only a day that has been
confirmed. A manual correction does not inherit a disputed source.

## A date in a page image

On the phone, `AgreementPageScan` uses the same bounded local page
rendering as the price check. A PDF with a possible date can start a
check without any prices. A PDF with both uses one pass. Recognition
must cover every page, within the 24-page limit. When a page cannot
be checked, leave the proposed days open. The person reviewing the
original can fill them in. This also applies to a booking when the
optional reader found a matching date in a smaller set of selected
lines.

`VisibleSchedule` needs the same role, year, both ends of the window
and the same page. Check possible corrections on all pages. Repeated
identical dates within the five-label limit can agree. An unreadable,
missing or competing observation can only withdraw support. A
cancellation deadline has its own role. The return day for a truck or
container has its own role too. A disagreement in an image points to
the page. It would be misleading to number that observation as a
selectable line. Discard the page images and raw recognized text
after the check. An independently typed correction does not inherit
the disputed citation.

`SchedulePageTests` draws a two-page, date-only agreement with
“Recogida cancelada” in a picture. A control PDF has the same
extracted text and different second-page pixels. Only recognition is
substituted. The test checks those pixels at the recognizer boundary,
the page warning, an interrupted reading, both reader paths and the
manually corrected offer on disk. `VisibleScheduleTests` exercises
missing pages, swapped stops, repeated dates and the limits.
`SeattleBookingChecksTests` compares two supported reply versions
with the unsent evidence. Recognition quality on a physical device
remains a separate release check.

## When one price contradicts another

Run the [same examples](../../schemas/vectors/agreement-prices.json) in
both orders, including the [expanded examples](../../schemas/vectors/price-context.json).
See the [measured results](quote-figures.md#changes-elsewhere-on-the-page).
Start with a clearly labeled $4,850 total and a $200 deposit.
Adding “El precio cambió a $5,800” should leave only the first field open.
“Sin depósito” should leave the second one open too. A waiver is a reason
to ask for confirmation. Only an explicit zero supports recording $0.
Even repeating the exact amount in a revision can require review.

1. `OfferReading`, `ReservationReading` and the portable reader gather
   labeled candidates. Separately, `AgreementPrices` and `pricerows.mjs`
   look beyond those labels, including in lines that can never supply a
   suggestion. Check for competing prices, alternatives, mixed currencies,
   changes of version, unclear units, separated or withdrawn amounts.
   A second representation of each line accounts for invisible marks
   and compatibility characters. It can only raise a question. Totals,
   deposits, balances, rates, shipment sizes and subtotals mean different
   things. Leave a supported independent field in place.
2. Keep short references to the places to check. The guide shows line
   numbers and can open the separate [itemized worksheet](itemized-estimates.md).
   If a potential access code was detected, it withholds the entire set
   of worksheet rows. A user can paste just the prices on a fresh sheet.
   Never copy the worksheet into a saved move.
3. On a phone the active message body gets a price check *before* the
   [inbox filter](decisions/0010-reviewed-incoming-items.md). Keep the
   original line numbers. In filtered messages since version 2 a questionable
   price keeps only its label. Reading a version 1 message also clears its
   prices because the surrounding wording is gone. Review these from the
   original. Proposals for other safe fields are still available. A quoted
   reply or signature can end the checked body. “From” can also be the start of a route. When there is a state,
   a route marker or a nearby destination, stop at the boundary but withhold
   earlier amounts, including any extra demand. Always compare what was
   read with what the sender actually meant.
4. For a new PDF review verify the saved digest before processing.
   When there is a price or possible date, `LocalAgreementReview`
   uses the [bounded local second pass](quote-figures.md#what-the-page-check-establishes)
   on every page. Even a plausible text layer can hide an updated amount
   in a picture. Results from the second pass stay in memory and need
   the exact same page sequence and bytes of extracted text. Require the
   same supported amount on its cited page. A mismatch in the picture
   points to a page, never a guessed text-layer line. A second pass that
   fails or exceeds the budget leaves prices and dates open. Cancellation abandons
   the review. No online permission is needed.
5. For a booking the optional reply can supply candidates from the exact
   selected rows. The same checks on the complete local original and
   visible pages still apply afterward. This is why a perfectly matched
   price on page two can stay open because of an unsent clause on page one.
   A user-entered amount cannot inherit a withheld suggestion’s attribution.

A paste is only a selection. The rules can miss ambiguous replies, new
wording and recognition errors. A matching reading cannot establish
authenticity or resolve which version applies. Long or complex documents
can require manual comparison. In particular a price check is limited to
5,000 input rows. On the guide, excess proposed worksheet rows can also
keep both prices open. Check the complete, current written agreement.

## Correct and check

The first view shows at most three groups of questions. The complete typed comparison
covers all recorded terms including cents, years, a missing carrier, price type,
valuation, deposit and cancellation. Shipment quantities have their own basis and
units. Changing the labels or scope can produce other warnings independently.

**On the phone**, `TermsReview` binds the current household, move, entry, earlier
version and size, relevant access commitments, PDF identity and reviewed fields.
Changing a relevant value resets the switch. The write repeats this check inside the
database transaction. An unrelated inventory edit does not invalidate the terms.
Messages cannot become an agreed version directly. When an agreed version is
entered the resident must separately confirm an agreement already exists.

**In the guide**, the real form logic first applies to a throwaway copy. A receipt
belongs to this open sheet, the current in-memory book, the day of review and all
form entries except the final checkbox. Editing clears it. A replacement sheet or
book cannot reuse it. A new confirmation is needed even after a one-cent edit.
Both the equipment and labor forms use this same step. Browser data remains in
memory until a resident explicitly downloads a copy.

Review is separate from selecting the planning reference, recording a payment,
making a booking, signing a contract or agreeing to a new date. A saved proposal
cannot be selected. The editable clarification draft uses the recorded amounts,
windows, changed field names and short questions. It leaves out vendor free text,
names, registrations, access details and pasted excerpts. Nothing is sent.

## Check a source

The phone saves each retained suggestion’s field and line number, plus a page
when it came from a PDF. Edited facts have no line pointer. A saved PDF and its
separate reviewed entries have different retention rules. Removing the document
disables the link. Removing the entry is a separate action. The portable guide
saves reviewed fields only. Importing the guide never fabricates citations.

For document labels, version 2 counts blank lines at the beginning
of a page. Version 1 first trimmed the page edges. A historical
reference uses exactly its original convention. An unknown version
cannot request a highlight. The line number refers to text extraction
order. This can differ from visual order on the page.

To open a saved citation `AgreementSource` requires the live move, household,
entry, user actor, exact reader version and a matching document. The reader
rechecks the digest, extracts text again and compares the typed field on the
cited line. It highlights a full literal line only if it is unique and selectable
on the specified page. A scan can still show a page without a highlight.
Repeated lines, a changed extraction or a missing original cannot support a
highlight. The device’s PDF views accept internal page destinations and ignore
external link actions. Physical tap behavior still needs a device check.

## Rehearse

Use the first comparison in the shared examples. The $4,850 quote becomes $5,220.
Pickup ends two days later and delivery seven days later. Protection and the
cancellation date also change. Access passcodes must stay out of the draft. Change
the new total by one cent after checking it. The result must now require review
at $370.01 higher. Keep the original quote and its payments unchanged.

`AgreementTests`, `AgreementSourceTests`, `TermsReviewTests`, `AgreementPriceTests`,
`SeattleBookingChecksTests`, `VisibleAgreementTests` and the guide tests
cover these checks, including a long rendered PDF, missing and ambiguous lines,
source removal and a stale review. See also [the iOS rehearsal](../testing/ios-rehearsal.md)
and B169–177.
