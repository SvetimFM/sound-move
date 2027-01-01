# Which payments belong to this offer?

A household pays a deposit of $250 on estimate #1, then gets $50 back
on agreement #2. Both refer to the same contracting parties. A later
agreement lists a different registration. On #3 the resident should see
the $200 in their ledger and a reason to verify the credit before paying
again. A dispute about #2 still has two receipts available.

## The decision belongs to a particular version

- A household assigns an actual payment or refund to an offer ID, or
  leaves it unassigned. A request, proposed deposit, reserved amount,
  cost estimate or other expense cannot create a payment. The full
  ledger counts each payment once and subtracts refunds in whole cents.
- Offer numbers are positions in the current list. They help tell two
  similar offers apart on screen and paper. Sync and deletion can change
  them. Neither a position nor a printed label is a relationship key.
- Walk back only along explicit links to older offers in this move. A
  receipt recorded on the chosen version counts directly. Earlier
  receipts count through consecutive versions that agree on company
  name, known role, registration and any separately named carrier. If a
  broker has no named carrier, leave earlier receipts separate.
- Use the [name comparison](registration-review.md) that preserves word
  boundaries, accents, punctuation and suffixes. Preserve registration
  prefixes and zeros. Allow formatting conventions for a recognized
  reference such as HG 00123 and HG-00123. An unfamiliar reference has
  to be the very same short printed sequence of letters and digits with
  at most one prefix separator. Empty, all-zero or ambiguous values
  never qualify. An accounting link cannot establish authority or
  confirm the identity of a person asking for payment.
- Once a comparison fails, older payments stay separate. Do not skip
  over a missing version, a replacement company, an unknown role or a
  different registration to find a convenient match. Sibling bids and
  later revisions never pay down an earlier offer.

## Private review, then a deliberate selection

The review step shows how a revision would affect existing credits.
It keeps the payment events, planning choice and dates intact. On the
phone, the short-lived review includes the IDs of relevant payments and
refunds. The write transaction recomputes it, so even replacing a receipt
with one for the same amount requires a fresh look. A payment on an
unrelated bid can arrive without interrupting review. In the guide,
changing the form or underlying move invalidates the preview.

Money identifies each source version and the first break in the chain
when earlier credits need a separate check. The price and linked net
stay visible, including net zero and a net refund. If receipts were left
out of this history, withhold the subtraction and invite reconciliation.
The [bill check](delivery-checks.md) compares credits on the bill with
receipts. The cost comparison lists the missing credit as an open question.
A disputed payee still takes priority. A subsequent independent call does
not move a receipt.

The [claim](after-delivery.md) and its optional evidence start from the
offer on the issue, even after the resident plans with another company.
A review notice stays on screen. It cannot add another offer's payment,
date, amount, reference or note to the draft. A household printing its
own full ledger can see all amounts and how they were treated. Notes
are optional. The guide and phone continue to use their existing files
and events. No inferred link or new financial information is saved.

When two prices look the same, [find the exact offer](offer-search.md)
by number and compare the current and proposed credits before
switching the plan. A refund on a later version can change the
comparison even when no recorded term changed.

## Reproducing the decision

Bars B1217–1238 grew out of a
$487.89 payment carried to a revised spelling at 5a3eb2d. Removing a
word boundary on the seller or carrier, or inserting punctuation into a
registration, reproduced the issue. The native regression test failed
ten assertions before the change.

Both clients read [58 cases](../../schemas/vectors/receipt-links.json)
in both directions. See `ReceiptSummaryTests`, `SeattleJourneyTests`,
`TermsReviewTests`, `receipt-links.test.mjs`, `check-history.test.mjs`
and the shipped-file test in `bundle.test.mjs`. The stress cases use
40 offers and 1,000 entries up to $9,999,999.99 each.

In desktop Safari at 320 × 600 CSS pixels, use **Try an example → Check
a delivery bill**. Open the agreed copy for Fictional Ferry, choose
**Revise by hand**, choose **Agreed terms** and change HG00026 to
HG00027. The preview explained both omitted receipts. After checking
and saving, #2 stayed selected. Selecting #3 showed the warning again.
Money retained the old $200 for the old issue. The selected comparison
read “No linked payments or refunds” and “Confirm earlier credits first.”
The keyboard path passed. Repeat on touch, with VoiceOver and during
a delayed sync using the [device procedure](../testing/ios-rehearsal.md).
