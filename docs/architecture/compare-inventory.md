# From a mover’s inventory to a question about the price

A resident has six dining chairs, a sectional, two lamps in different
rooms and plans for 34 boxes. The mover lists four chairs, a loveseat,
one lamp and 18 cartons. The useful first result is two count gaps and
two lines to place. The lamp needs a room. A loveseat may be a separate
piece. Nothing in the text says the sectional has a count of zero.

## A short review

Choose **Read the mover’s list** inside the offer’s count comparison.
Try this table with tabs between columns. Both clients also accept
`Item,Quantity`, a labeled third column for the room, semicolons or
plain lines such as `4 × Dining chairs`. A bare item name has no count.

```tsv
Artículo	Cantidad
Dining chairs	4
Loveseat	1
Cajas	18
Lamp	1
```

1. Set the planned total to 34. Check the two proposed gaps. Look at
   the unused lines. Match the lamp to the office if you can establish
   that the office lamp is the one on the quote.
2. Check the entire offer, any exclusions and the other moving pieces.
   Only then record an absent sectional as zero. Leave the second lamp
   unchecked if you have no answer. Assignment and omission are reversible.
3. Check the proposed changes, including any totals. Apply to the form
   and review it. Saving is separate. The price, household, saved vendor
   checks, payment history and other versions stay unchanged.
4. Preview the correction request. Start with two differences, one
   omission, a question about 18 versus 34 boxes and a request for a full
   written price. Adding the names is optional. Both versions omit the
   room names. An item label can itself contain private details. Always
   read the final text before deciding whether and how to share it.

## A quote to try without setup

In the [offline exercise](../../kit/README.md#find-gaps-in-a-quote),
`quoteExercise` creates its own fictional move. The paper rows match
the two practice estimate pages. The three answers are temporary. The
exercise verifies the original move is still open and unchanged, then
passes the two quantities and the planned box count to the regular
comparison form. The uncertain lamp stays unanswered. The optional rug
never enters the household. The correct answer is specific to the
exercise. Real comparisons accept 77 as an actual quantity.

The offer card shows the difference for each unequal pair of known
counts. It lists up to three loose lines, puts the rest in **What the
bid covers** and shows a box difference outside that disclosure. A
zero on the offer is a recorded count. An unanswered field cannot
produce a difference. No difference changes the amount due.

[Focused tests](../../kit/test/quoteexercise.test.mjs) cover the original
paper, invalid answers, saving and reopening, both drafts and normal
count entry. The [built tour](../../kit/test/bundle.test.mjs) also checks
what happens to personal setup on entry and exit.

## Data and trust

The source of a **recorded** quantity is the resident. The previously
[checked printed counts](printed-counts.md) on a quote have their own
evidence. A comparison does not create evidence for an extraction.
Choose the source for this version of the offer.

| Input | Meaning | Bounds and recovery |
| --- | --- | --- |
| Paste, TXT, CSV, TSV | Local text supplied by the resident | UTF-8, up to 100,000 bytes and 500 nonblank data lines of 300 UTF-16 units each. Headers are Item and Quantity with optional Room, in any order. Use one physical line per record. The original text stays editable. |
| Paper or photo | A temporary reference for the resident | On iPhone, read names or type beside one page, up to 48 lines. Always enter the count. The guide can show one local JPEG or PNG beside the text field. Type each line there. |
| Saved PDF on iPhone | A fresh, local reading of a linked file | Check blob digest, length, page count and current move. Read up to 1,000 pages and 200,000 characters, retaining at most 500 explicit inventory candidates in this review. Cancel between pages. Check the original for missed rows. Restore a missing file or work by hand. |
| Rows checked in the quote reading on iPhone | Only those explicit count rows which passed both source checks | Review available lines, check any limitations and inspect the original page. A partial reading cannot establish what the whole offer covers. |

A PDF can have an inaccurate text layer, folded columns, overlapping
tables, crossed-out prices and handwritten changes. Local reading can miss
these. The page action opens the corresponding original and highlights
a match only when the text selection is unique. A local PDF proposal
does not meet the dual text and rendered-page standard for an automatic
quote comparison. None of these actions grants a network permission.

### Check a photo against the right offer

A row number can look exactly like a count. On the [paper route](decisions/0021-printed-inventory.md#comparing-an-offer)
Apple’s reader can suggest a name. The resident enters every quantity
and confirms the checked lines belong in this offer. `PrintedList.offerLines()`
requires an exact round trip through the offer parser, including the name,
count, text and order. Reject a row the parser would drop or reinterpret.
A canceled or superseded confirmation cannot return text. The original
household, move, offer version, source inventory and pending count fields
must still match. The picture never becomes a quoted source citation.

The guide uses the same [temporary photo viewer](../../kit/README.md#type-beside-a-photo)
as the household list, attached to the current offer editor. It reads
no text. Closing either disclosure clears the picture. Only the user can
enter lines. Both clients return to ordinary line review. Applying a match
fills blanks in the form. Saving that form records the comparison. Neither
step changes the mover’s price or how many things are in the home.

[Check with two practice sheets](../testing/room-scan.md#check-an-estimate-on-paper).
The sample household expects six chairs and 34 boxes. The offer includes
four chairs and 18 boxes. One unclear lamp is a question. Recording zero
would instead claim the resident checked the complete offer for it.

## Comparison rules

- `OfferRows` and `offerrows.mjs` use the same generated count grammar.
  A declared quantity in a table or an explicit count on a single line
  is necessary. A recognized exclusion or item-number heading suspends
  proposals until a fresh inventory heading. A trailing qualification
  can also disqualify the preceding line, including across a page break.
  This is a conservative grammar. Check unfamiliar headings by hand.
- The target set consists of moving or undecided loose pieces and a
  separate box field. Do not recount contents or add a numbered count to
  an inventory carton count. Manual totals replace a source. An empty
  numbered series stays unknown, even after importing and editing the
  worksheet. Zero requires an explicit number or omission.
- `OfferListReview` and `Row.begin` propose only one-to-one matches.
  Compare the complete name using common plural pairs. Respect a supplied
  room. Hold repeated rows and repeated target names without a unique
  room. Never overwrite an existing field. Assignment uses identities.
  A proposed omission excludes all assignments to that piece until undone.
- More than one carton row needs explicit selection of the separate
  groups and confirmation that totals and duplicates were left out.
  Selecting an individual carton group is a person's decision. One loose
  count is bounded at 10,000 and the total for boxes at 100,000.
- Pairing changes clear approval. The exact source and current targets
  must still match at application. App storage checks the current move,
  offer family, services, linked reading, room and box membership, counts
  and prior comparison inside the write transaction. The guide compares
  a fresh snapshot before replacing the worksheet.
- A saved comparison contains references, counts, box basis and terms.
  The reference text, unpaired rows, source file name and private matcher
  state stay outside it. A portable household still contains the resident's
  own belongings and rooms. Keep it private.
- A revised offer starts without answers. Earlier counts have a private
  line-by-line comparison against currently loose items. Unchecked and
  zero are distinct. Keep the earlier version to preserve the comparison.

## Reproduction

`schemas/vectors/offer-rows.json` contains 88 shared examples. Run
`node --test kit/test/countlines.test.mjs kit/test/offerrows.test.mjs`
and `OfferListReviewTests`, `SeattleScopeTests`, `SeattlePlannerTests`,
`OfferListStorageTests` and `SeattleDemoTests`. Regenerate the rules
with `node kit/make-countlines.mjs` when the grammar changes. Run the
AI verifier and extraction eval as well. Use the
[rehearsal and the 247-piece spreadsheet](../testing/ios-rehearsal.md#review-the-movers-inventory)
for the UI and handoff checks.
