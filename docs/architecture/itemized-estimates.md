# Checking an itemized estimate in the portable guide

Start with **Check charges** on the welcome screen, **Movers → Check charges &
credits**, or the same link under **Price & protection** on an offer. The last
path leaves the offer form mounted and keeps the existing review intact until
someone chooses an amount to carry over. A relative without a plan can use this
worksheet on its own. **En español** changes instructions, field names, warnings
and the question for the mover. The rest of the offer editor uses English.

The [separate iPhone worksheet](checking-a-written-price.md) uses the same
price examples, currency syntax and arithmetic checks. It has no connection
to an open quote form. Both readers check nearby wording such as a unit
price or condition. Compare the entire document even on an exact match.

## A walk through the example

Try **Check charges → Try an example**. Compare $5,000 for the move, a $300
packing credit, $150 for fuel and $95 for parking. With the credit
subtracted the list adds up to $4,945. The printed price is $4,850. The
question asks about the $95 difference. Keep the $200 request for a deposit
separate. Neither the size of that difference nor a matching price says what
is payable, what is included or whether to trust the caller.

Edit a line. The original entry remains in view. **Leave out** and **Undo
exclusion** let a resident test the effect of a line without losing its
source. Delete a hand-entered row with **Remove**. A change invalidates the
earlier check. Exit the example to return to any text entered before trying
it. Practice values have no path into an offer.

## From selection to reviewed fields

1. `pricerows.mjs` scans a single plain selection locally. A reviewer can also
   start with the open form's current numbers, enter everything by hand or
   check prices located during **Paste an estimate or agreement**. Use one
   description and one USD price per line. No page is uploaded. The reader
   only knows what was included in the selection. A missing line has to be
   checked in the original.
2. `scripts/quote-numbers.mjs` writes the shared token patterns for Swift,
   TypeScript and the file. The amount must account for the entire token.
   Credits can use a negative sign or matching parentheses. Ambiguous signs,
   conflicting totals, unsupported currencies, repeated services, rates,
   payment records and deposits have different meanings. An unclear line
   stays open until it is edited or left out. Checking two separate similar
   visits requires a second confirmation. The checker cannot infer whether
   two differently named items were actually the same service.
3. `linecheck.mjs` builds immutable snapshots. Each visible proposal has its
   own original line number and safe text or an instruction to check the
   original. Changes create a new snapshot. A receipt in a weak map refers to
   exactly one checked snapshot. A price of zero is explicit. A blank total
   or deposit is unknown. An empty list has no computed sum.
4. `itemized.mjs` renders eight rows per page and a focused list of issues.
   Review precedes any sum. A signed difference equals written total minus
   charges plus absolute credits. All operations use whole cents. Even 500
   maximum-size charges of $9,999,999.99 plus a maximum comparison amount
   stay below the exact integer limit. An answer contains numbers and counts.
   The editable question uses only the answer. Unsent English and Spanish
   edits are separate. No button sends them.
5. The form receives only a chosen **written** total, deposit or both.
   It cannot use the sum, inferred payment or question. The return checks
   the originating move, open form, setup revision and both previous money
   strings. It dispatches normal input changes to require another terms
   review before save. An unanswered two-city setup still requires a choice.
   Saving does not book or pay anyone. Canceling leaves setup where it was.

## Boundaries

The paste cap is 200,000 UTF-8 bytes, 5,000 physical lines and 502 recognized
rows. Stop at 500 included charges and credits, one total and one deposit.
Never continue with a shortened selection. The scanner allows up to 300 UTF-16
units per price line and 120 per service name. Use a decimal point in either
language. Long or unclear labels can be replaced by a short description.

Omit addresses, names, payment information and access instructions. Screening
can miss private phrases.
A pasted agreement can retain supporting excerpts in its own unsaved editor
while it is open. Closing the separate worksheet clears its rows, draft
question, transient selection and return callback. Page exit also clears it.
There is no storage, logging or network call in the checker. Printing while
inside it uses the blank checklist. No worksheet records are added to the
move, protected or plain. A user can still copy or take a screenshot.

## Verification

Run `node scripts/quote-numbers.mjs --check` and `pnpm kit:test`.
`linecheck.test.mjs` covers signs, cent arithmetic, duplicate handling, bounds
and source edit invalidation. `itemized.test.mjs` checks language switching,
drafts, corrections and the last page. `bundle.test.mjs` exercises the exact
inline script through the two-city choice, old review, one-field return,
fresh review, protected download and reopen. Its form adapter cannot measure
layout or screen-reader speech. The same $4,850.01 Seattle to Kent scenario
was exercised in a 320 × 600 frame in desktop Safari. The $0 deposit kept
the service notes intact and the plan offered the Washington permit check.
Repeat with a real phone, text enlargement and VoiceOver before release.
