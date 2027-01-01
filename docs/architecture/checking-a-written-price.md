# Do the charges add up?

A neighbor is about to discuss a deposit. They have an email and no
saved move. On iPhone open **More moving tools → Check charges** or
**Revisar los cargos**. The same worksheet opens from **Money**.
The [portable guide](itemized-estimates.md) has a **Check charges**
shortcut before setup and an option to bring two selected numbers back
to an open estimate. A phone check stays separate from every offer.

## Read one page together

Use **Try an example**. The example is fictional.

| Written line | What the checker does |
| --- | --- |
| Move, $5,000 | Adds $5,000 |
| Packing credit, −$300 | Subtracts $300 |
| Fuel, $150 | Adds $150 |
| Parking, $95 | Adds $95 |
| Total, $4,850 | Compares this figure with the list |
| Deposit requested, $200 | Shows this separately |

The list adds up to $4,945. The written price is $95 lower. Ask for an
itemization that explains the gap. A $95 parking charge is a reason to
ask what the mover included. It doesn't prove that parking caused the
difference. Even a match leaves questions about omitted work, later
changes, the payee and what, if anything, is owed.

For an actual check, keep the complete document. Use **Enter by hand**
or paste only relevant lines. Omit names, contact information, addresses,
codes, payment details and instructions about entering a home. Choose
**Read price lines**. Use one description and one USD amount on each line,
including the currency symbol. Put the unit on the same line. Mark a credit
with a minus sign or parentheses. A decimal point works in both languages.

Read the source beside any proposed correction. If an amount isn't clear,
get it in writing. **Review flagged lines** finds a conflict even near
the end of a long list. Change the entry, leave it out or undo an exclusion.
Add a missed service by hand. Check each possible repeat and read the
whole estimate before confirming **Compare amounts**. Read the question
over the phone or write your own. Closing clears this check.

## Which numbers survive a change?

- `ChargeReader` recognizes possible prices, preserves physical line
  numbers and counts other nonblank lines. A blank line doesn't detach a
  condition. A row may be a suggestion, an omission, a question, or a
  reference to check in the original when the text cannot be shown.
  Another occurrence of the same total still needs a decision.
- `ChargeSheet` carries a new revision for every edit, exclusion, restore or
  removal. A manual entry can be deleted. A pasted row keeps its place and
  undo restores its last correction. An excluded line cannot enter a sum.
  A service correction must have a valid name, direction and amount.
- `ChargeReview` accepts a read response only for its own pending request.
  Closing, retrying or using a practice estimate cannot apply a late result.
  A row action carries the list revision. Each opened editor has a distinct
  identifier even on the same revision. A late keyboard event, row action
  or confirmation cannot write into an unrelated edit. Leaving a practice
  sheet returns to any previously entered selection.
- `ChargePage` shows eight lines at a time. After resolving the last
  flagged item the full list opens on its page. `ChargePresentation`
  prepares counts, headings, warnings and wording. A language change
  preserves the selection, the price, the page and review decisions.
- `ChargeComparison` requires an explicit confirmation on the same
  revision and a separate confirmation for repeats. The result has
  amounts and counts, without any source text or service names. Sum the
  charges, subtract the absolute credits, then subtract that net from
  the written price. All computation is in integer cents. Missing amounts
  stay unknown. A stated zero and a sum of zero are distinct from a blank.
  An unusual deposit or negative sum is called out separately.
- `ChargeCheckSheet` receives a language choice. It has no household,
  document store, clipboard reader, model, analytics, send, payment or
  acceptance interface. The view hides its content while inactive.
  Device screenshots, keyboards, the system pasteboard and the original
  email remain outside the worksheet's control.

## When an amount needs a question

“Fuel up to $150”, “Packing already credited $150” and “Embalaje opcional
$150” need a decision. A storage description with “up to 30 days” can
still have a clear fixed price. “Por hora” beside a total can change its
meaning. A complete separate rate like “Tarifa: $180 por hora” can precede
a flat price. A fragment such as “Service: per hour” cannot give that
assurance. The same neighbor checks apply across pages when the document
reader has them. Measurement evidence keeps its separate rules.

The checker only sees the selection. A pasted amount could lose its unit,
a later price or a condition on another page. Wording and layout can defeat
pattern matching. A label can conceal an address, or two names can mean
the same service. A duplicate flag is a reason to look again. The only
authority for a correction is the user's reading of the full agreement.

One selection can contain 200,000 UTF-8 bytes, 5,000 physical lines and
502 candidate rows. Price lines and labels are limited to 300 and 120
UTF-16 units respectively. At most 500 services, a written total and a
deposit can count. If the list exceeds the limits, narrow it and compare
with the original before drawing a conclusion. A rejected paste leaves
the text editable. No partial result is presented as the complete list.

## Evidence for B1541–1600

Before the change the portable reader added 29 of 36 ambiguous service
examples and the quotation verifier accepted 32. A further test set
exposed 72 incorrect citation decisions. A first fix let a complete
Spanish rate obscure the next page's total in the text and rendered-page
checks. Retain both the adverse and the clear controls.

- `scripts/quote-numbers.mjs --check` via Node verifies patterns shared by
  the portable reader, TypeScript verifier and Swift. `kit/make-charges.mjs`
  generates phone wording from the browser labels and phone-specific copy.
- `schemas/vectors/charge-review.json` exercises 47 price lists, 36
  ambiguous labels and 101 neighboring-line examples in Swift and in the
  browser logic. `quote-numbers.json` has 470 complete amount or measurement
  citations, including cross-page controls, in Swift and TypeScript.
- `ChargeReaderTests`, `ChargeSheetTests` and `ChargeReviewFlowTests` exercise
  source handling, accounting, changes and cancellations, private fields,
  a 501st row and delayed responses or edit events. `PriceContextTests`
  independently exercises text, visible-page evidence and the decision
  on each total and deposit. `kit/test/charge-review.test.mjs` exercises
  the actual portable readers. The [return to an offer](itemized-estimates.md)
  is tested separately in the built file.
- [On-device rehearsal](../testing/ios-rehearsal.md#check-charges) still
  needs a device. A successful compile or parser run cannot measure
  keyboard focus, VoiceOver speech, screenshots or truncation.
