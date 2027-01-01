# Compare counts on the printed survey

A household plans to move a sectional, six dining chairs and 34 cartons.
The bid lists one loveseat, four dining chairs and 18 boxes. Names and
counts support 22 of the 41 planned units. The comparison shows 54%
and asks for a check. It shows both furniture names, the chair shortfall
and the carton difference. There is no presumption about the price of
any additional service.

## What the reader can establish

The `extract_quote` v6 prompt asks for complete inventory lines and explicit
quantities. The gateway checks the line. The app checks it against its
own text independently and compares it with Vision’s reading of the
rendered page. A bare noun, the right noun beside the wrong quantity,
a citation inside a longer sentence and an excluded section all fail.
A second occurrence or a second proposal for one label requires review.
Headings, item qualifiers, OCR and columns vary, so failures include some
legitimate lines. Neither the parser nor OCR can reliably recognize all
markings on a page. This is a comparison of the lines found. Check the
whole document, including handwriting, strikeouts, tables and exclusions.

The only extra provenance on a new, locally reviewed reading is a rule
named `printed_goods`, version 1, with the number of proposals checked.
It references the same document and run. The event retains supported
lines with their original citations. Failed lines do not enter that list.
The projection pairs that number with the extracted terms in one local
JSON value. Legacy cache entries and events remain readable. On replay
the number must agree with a unique, correctly scoped rule. A text-only
run cannot attest to a rendered check. The record describes the checks
performed by this software. It does not authenticate a writer or a mover.

## When a score is useful

`QuoteShipment.current` uses `WrittenComparison` for the actual move. It
leaves the older broad category matching out of the live analysis, cost
questions and ranking. Explicit quantities, exact labels and a small
list of common plural forms can pair. The native portable-list tag
prefix is removed for comparison. A color, type, size or material stays
part of the name. Numbered cartons replace their contents. A second
estimate for those same cartons or a repeated assignment interrupts
comparison. Keep the count for each identical loose group on one line,
or check separate rooms by hand.

The numerator is the lesser quantity per matching name, plus paired
cartons up to the planned number. The denominator is all loose units
and planned cartons. A missing count stays a question. Extra goods remain
visible. A shortfall cannot round to 100%. An estimated household quantity
keeps the percentage open, as do empty, older, partial, oversize and
ambiguous readings. Price scenarios can still use a known household
volume. Neither these rows nor an unanswered count can change a price,
book an offer or edit the household list.

On the quote card, open **See printed counts**, then select a line to see
its page. A highlight requires one exact whole line. When a scan cannot
be highlighted the sheet still shows the cited words and page. If the
reading changes, reopen the sheet. The prewritten request asks the mover
to reconcile counts without listing belongings.

## Reproduce

- Run `node --test kit/test/countlines.test.mjs` after regenerating rules
  with `node kit/make-countlines.mjs`.
- Run the AI package tests and `extract_quote` evaluation. The 22-case
  fake adapter checks the harness and field scoring. It provides no
  measure of real provider accuracy.
- `inventory-citations.json` covers 199 examples with 224 proposed rows,
  including the 20-row synthetic survey from `large-inventory-list`.
  `InventoryCitationTests` checks both passes, missing OCR and the facts
  actually kept. `CurrentQuoteTests` checks comparison, privacy and
  independent analysis. `CountStorageTests` exercises a disk reopen,
  new readings, unrelated edits, replay and mismatched evidence.
- Inspect a real multi-page survey and a scan with VoiceOver before
  release. The fixtures exercise supplied strings and cannot establish
  OCR accuracy, legibility or accessibility on a phone.
