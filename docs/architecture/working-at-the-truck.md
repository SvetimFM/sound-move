# Working at the truck

Resident expectations B1105–1140
apply to two independent clients. The iPhone reads a household record
that can receive new events. The offline guide has one editable copy in
one tab. Opening another copy replaces the working move after a review.
Two saved copies do not merge.

## Questions in order

1. **What am I counting?** Name the current list and give its whole
   count. A search narrows the visible lines. One result could be six
   chairs, one of which is still unchecked. A damaged arrival counts
   toward receipt. A missing observation is a decision. Consider every
   held-back item separately. Search never writes an observation.
2. **Who is here?** Keep help, the office's response and the truck
   worksheet easy to reach. A payee dispute should survive reading a
   registration number. Never clear it on a list change. See the
   [truck check](../product/journey.md#check-who-arrived).
3. **What changed?** Keep the question about weight, the new charge,
   and the delivery problem in one named section. Crew and notes have a
   different section. Surface a running shift outside the section. Keep
   callbacks, notes, photos and claims separate.
4. **What have we paid?** Lead with all payments net of refunds,
   all extra requests and other expenses. Keep requests in their own
   total even when the household reports a resolution. The comparison
   uses only linked payments and refunds for the offer. The ledger
   always shows the individual entries.

## A stage is a specific decision

| Starting stage on iPhone | Choice | Result |
| --- | --- | --- |
| Planning | Start pickup | Save the pickup snapshot. No box is marked loaded. |
| Planning or pickup | Already at delivery? | Review the shortcut. Keep earlier records. Never create a missing pickup snapshot. |
| Pickup | Finish loading | Review current counts. Unchecked lines can still be delivered. |
| Transit | Start delivery | Change to arrival checks. |
| Delivery | Close move | Review the count and open reports. Leave all entries in place. |
| Closed | Reopen delivery | Resume counting. No earlier observation changes. |

`TruckStageReview` captures the phase history, move, route, plan,
chosen offer and checks, active load identities, boxes, observation
and photo references, stickers, extra requests and problem updates.
Read the count and decide from that snapshot. When shown, **Cancel**
keeps filters. **Show the unchecked line** clears search and photo
filters and jumps to the latest pending results for this move and stage.

`HouseholdStore.saveTruckStage` reads the board inside the writer
transaction. Rebuild the basis there. A matching aggregate is inadequate
when two phones checked different boxes. An intervening phase change
also matters if the current stage happens to agree. Acknowledging an
unchanged record and adding a journal note leave the decision alone.
One request has a stable event identity. Append the existing stage event
and verify the effective last phase in the same transaction. Repeated
confirmation cannot advance a second time or revive a removed change.

An observed conflict requires a new review. A committed stage followed
by a display error asks the resident to reopen the move. A phone can
only compare what it has received. No local transaction can detect a
change still offline on another device. Compare the
[handoff record](decisions/0011-handoff-record.md) after sync.

## One-tab rules

Switching lists reindexes the search, restores its text, filter, open
tools and keyboard focus, and announces the new total. **Change stage**
shows both counts and shortcuts to the unchecked lines. The shortcut
discards the search, keeps the stage, focuses the checkbox and makes no
edit. The separate stage save changes the plan. Corrections to earlier
observations stay available. Starting a different move clears view state.

A one-tap action must still belong to this screen, the same list, a
single piece and a blank check. Group counts and amendments go through
the editor. If a mark removes the focused result from a filtered list,
focus moves to a visible result or the empty explanation. At twelve
lines a return shortcut and public help travel with the list on screens
with space for a sticky row. Short screens keep it in ordinary flow.

At 17 lines the guide adds [page controls](finding-pieces.md). Counts
and urgent help stay outside the replaceable list. Search and the
pending and separate filters consider every line. Keep the review of an
earlier decision available even when the quick check is absent.

## Rehearsal results

These Safari results precede the 16-line pages. Repeat the exercise with
the [new controls](finding-pieces.md#rehearse-with-a-keyboard-and-phone).

Desktop Safari with a local file in dark appearance, simulated layout
widths, default text. These measurements include the practice banner.

| Viewport | Earlier layout | Current layout before scrolling |
| --- | --- | --- |
| 320 × 600, fictional family | The delivery count was below the controls. | Both languages of help, list choice, 4 of 7 received, 1 unchecked, 2 missing, 1 damaged and the full dispute warning fit. |
| 375 × 820, fictional family | Seven actions separated the heading from the list switch and count. | The count precedes the dispute. The company check, truck worksheet and stage action also fit. |
| 1024 × 840, fictional bill | Tools preceded the amounts. | $200 net paid, $2,400 requested and $34.50 other expenses appear above entry. The offer comparison is alongside. |

A search for an absent vase survived a switch to pickup. Returning
through the stage review focused the pending checkbox and showed just
the six chairs. Cancelling the weight question returned to the open
disclosure. **See ledger** moved focus to the heading. A separate
synthetic import of 247 boxes across eight rooms took 13 review pages.
Searching for Box 200, marking it loaded, switching to delivery and
marking the same box received left 246 unchecked. Opening help over the
history and returning preserved the expanded record. The move remained
in planning until cleared. No household data was used.

`kit/test/movingday.test.mjs` tests ordering, totals, eligibility and
paper output. `kit/test/bundle.test.mjs` exercises the shipped handlers
against a small UI adapter. `TruckStageReviewTests` and
`TruckStageStoreTests` exercise the decision and SQLite transaction.
[Native runtime and accessibility checks](../testing/ios-rehearsal.md#reviewing-a-handoff-with-work-left)
remain separate from a successful compile.

For a check of several pieces in one carton, see
[Checking the contents](checking-the-contents.md).
