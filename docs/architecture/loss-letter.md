# One written claim for several losses

B1021–1060 cover a resident's decision to assert a claim. The
[delivery problem](delivery-problems.md) concerns a delay or refusal.
The [photo comparison](photo-inspection.md) supports a personal
observation. A request for review asks a question about one problem.
A written claim identifies the shipment and losses, expressly holds
the carrier responsible and requests a particular sum. Only the resident
can decide whether to make that statement, to whom and when.

## Who can open what

In the iPhone app, **More moving tools** and the public help at the truck
open a blank worksheet. Only a private move in Issues, Truck or saved
help can offer reports and supporting files. In the offline guide use
**More moving tools** before setup or **Issues** in the current tab.
Both support English and Spanish. A language change rewrites the standard
letter, preserves the household's words and clears every approval.

1. Check the service and actual carrier. A booked method and route inform
   the initial choice. The household can change the instructions without
   editing the underlying move. No deadline is calculated.
2. Enter the carrier, claimant, a shipment reference and letter date.
   No vendor field becomes the recipient automatically. A carrier name
   recorded on an open report can be a private hint. A difference from
   the letter, including a punctuation difference, requires a separate
   check. Compare the transport papers and contact an office independently.
   Identical spelling proves nothing.
3. Include individual open reports or add losses manually. Only the
   missing and damaged counts come across automatically for an included
   report. Reusing a screened name and reusing a requested amount are
   independent decisions. Describe the damage in your own words.
4. Review the actual text and who should receive it. Approve the assertion
   and amount, check the copy for private information and make a deliberate
   choice to copy, print or open a share sheet. Add required paperwork,
   contact information and signature according to the carrier's process.
   Keep proof of delivery of the claim. If you file, update individual
   reports in Issues and use **Add a follow-up date** to choose a reminder.

The working letter is temporary. Closing it or losing the session can
discard the work. There is no new event, persistence in a plan, background
copy, model call, claim transmission, tracking request or status change.
Keep separate private copies. Closing, switching moves or deleting Homer
records cannot retrieve downloads, clipboard text, printed pages or data
already handed to another app.

## Facts and checks

- `LossSources` and `claims.mjs` read current open property reports.
  A dispute about a charge, an unchecked piece, a submitted report,
  a recovery or a closed matter does not become a fresh loss. Submitted
  and resolved states depend on explicit household updates. A later
  finding, scan or corrected tally can retire a report. Uncertain or
  inconsistent lines require a check against the original inventory.
  The manual path has no independent knowledge of a previous filing.
- Keep known agreement versions separate. Check direct box membership
  on iPhone and explicit matching summaries where available. Check
  descriptions for duplicates after folding case, accents, spacing and
  punctuation. These checks cannot establish whether two differently
  described articles are the same. In the guide a handwritten carton
  description is the only hint of its contents.
- One line covers up to 500 affected pieces. A group of six chairs with
  three present, one of those damaged, two missing and one unchecked
  contributes one request. A $42.13 request for that group plus $100.04
  for a table yields $142.17. Each of the 100 possible lines has one
  positive USD amount up to $9,999,999.99. Arithmetic uses integer cents.
  Replacement cost, repair cost, declared value, price estimates and extra
  demands never enter the sum by themselves. The amount is the household's
  request, with no determination of value, liability or recovery.
- `LossField` and `claims.mjs` check the individual fields before
  rendering. Check both literal and normalized values for hidden
  characters, contact patterns, access instructions and payment language.
  A shipment ID has its own narrow alphabet. A legitimate reference can
  resemble a phone or card number and be refused. Use the carrier's
  process in that case. These checks cannot recognize every secret or
  determine what a bare number means.
- On the phone `LossSession` separates worksheet, pending line edits,
  evidence, review and approval. A session identity binds included records.
  Check the active owner and a fresh move in the same store read. Recheck
  before preparation, at completion and before sharing. The expected
  move, route revisions, service, phase, roster, ordered observations,
  offers, latest issues, values and evidence must still match. A server
  receipt timestamp alone changes no claim fact. A changed source closes
  the private worksheet, clears evidence and invalidates previous approval.
  The offline guide requires the same book object and contents, as well as
  matching preview text and current checkboxes. Its printer target is
  isolated from the plan. Printing before approval shows a neutral message.

## Evidence and file boundaries

The guide prints or copies only the approved letter. Browser print settings
may append headers, footers and file paths. Turn these off in the preview.
The iPhone text option also contains the letter alone. The iPhone PDF
can add up to six photos and twelve document pages, fifteen attachments
in total. It starts with none. Eligible photos are linked to the chosen
reports, grouped by observation. Other move-specific documents are available
for deliberate page selection. A document label on screen never includes a
filename provided by someone else. Repeated image fingerprints and repeated
pages from the same byte-identical file are rejected.

`LossPacket` reads encrypted originals with the owner's keys, checks
their fingerprints and aborts on an unavailable source. The page renderer
checks the source's page count and copy permission, bounds, text, annotations
and form values. It paints the selected crop box on an opaque, bounded
bitmap. Photos are decoded, oriented and redrawn as pixels. The packet
includes all **visible** details on the selected image or page, including
incidental faces, addresses or secrets in pixels. No OCR guarantee or
automatic redaction is implied. Inspect each page. Omit a source when in
doubt. The visual copies cannot replace originals or a carrier's required forms.

The text renderer measures blocks and keeps each amount with its property
description. A missing glyph or failed layout withholds the file. The
output is capped at 40,000,000 bytes. Checks run on finished pages and
after finalization. An incomplete or canceled job offers no PDF. The
resident can remove a failed attachment without opening it. The final
review is over the exact bytes. After a separate confirmation the share
action checks the live record and rereads the selected originals, then
offers those reviewed bytes through an item provider. No shared temporary
path is used. No household state is inferred from the activity result.

## Official references checked December 28, 2026

These instructions concern loss and damage on a covered move. Confirm
the whole shipment, transport mode, filing recipient, form, service terms
and deadlines with the carrier and appropriate regulator.

- For a covered Washington household goods move,
  [WAC 480-15-800](https://app.leg.wa.gov/WAC/default.aspx?cite=480-15-800)
  sets the nine-month period from actual delivery or, for nondelivery, the
  originally scheduled date. The customer must identify the property,
  provide a bill of lading copy and pay proper moving charges before filing.
  A disputed demand needs prompt review with UTC. The
  [UTC guide](https://www.utc.wa.gov/MovingGuide) discusses inspection and
  uses expected delivery language. The bill of lading in
  [Tariff 15-C, section 6](https://www.utc.wa.gov/sites/default/files/2026-01/TV-250890%20-%20Tariff%2015-C%20-%20Effective%2020260101.pdf#page=28)
  discusses reasonable time for nondelivery. Ask UTC immediately about a
  disputed date or partial delivery. Homer never chooses a later deadline.
- [WAC 480-15-810](https://app.leg.wa.gov/WAC/default.aspx?cite=480-15-810)
  specifies ten business days for written acknowledgement. The guide
  says ten days. Homer follows the rule. Check for payment, refusal or an
  offer within 90 days and written reasons or a final offer at 30-day
  intervals if unresolved.
- For an interstate household move see
  [FMCSA's guidance](https://www.fmcsa.dot.gov/protect-your-move/what-if-problems),
  [49 USC 14706(e)](https://uscode.house.gov/us/usc/119-120/t49/s14706/)
  and [49 CFR 370.1](https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-370/section-370.1).
  FMCSA advises filing within nine months of delivery. Under the statute a
  carrier cannot set a shorter filing period for a covered claim. Confirm
  the contract and unusual delivery situations promptly.
- Check [filing](https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-370/section-370.3)
  and [supporting records](https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-370/section-370.7).
  Identify the shipment, assert carrier responsibility and ask for a
  specific or determinable sum. A damage notation alone falls short.
  For a proper federal claim, [acknowledgement](https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-370/section-370.5)
  normally follows within 30 days unless already paid or declined in
  writing. Review [disposition and updates](https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-370/section-370.9)
  at 120 days from receipt and every 60 days thereafter if pending.
- A rental, storage, insurance, other-state or unresolved service question
  needs its own review. The guide makes no assumption about coverage for it.

## Repeat the checks

Edit `kit/src/claimwords.mjs` and run `node kit/make-claim.mjs` for
the shared wording. The tests compare the generated file and use the same
[synthetic letter cases](../../schemas/vectors/loss-letter.json) in Swift
and JavaScript. Run the full kit tests, `LossLetterTests`, `LossReportTests`,
`SeattleDemoTests` and `SeattleClaimReviewTests`. Setting
`HOMER_TEST_LETTERS` to an existing scratch directory emits synthetic PDFs
for independent inspection. Use `pdfinfo` and `pdftotext -bbox` on both
100-line examples. Check letter dimensions, all line numbers in order, a
price alongside each description, margins, accents, page numbering and
the selected rotated evidence page. The synthetic copies stay out of
the public kit. Also try the [guide walkthrough](../../kit/README.md#prepare-a-written-claim)
and [device rehearsal](../testing/ios-rehearsal.md#one-claim-about-several-losses).
