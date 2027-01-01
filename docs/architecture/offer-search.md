# Finding a specific estimate or revision

**Movers → Find an offer → #2** opens the second recorded version.
A household can check a changed carrier, pull up the earlier written
price or start a manual revision. Opening a result never sets prices
or dates, accepts a change, records a payment or contacts a company.

In the delivery example both records say Fictional Ferry and $4,850.
A $250 payment belongs to the first copy. A $50 refund belongs to
the second. The planning question is which version to compare against.
It is possible to see $250 beside one, $200 beside the other, and
$200 net across the move without moving any money. Confirm the actual
balance with a trusted office. See [receipts](receipt-links.md).

## Reaching the decision

- Start with the selected version, followed by the other entries,
  newest first. Keep the original numbers on the list, terms, checks
  and [side-by-side comparison](offer-choices.md). Without a selection
  say so above the newest entry. A proposal stays out of the plan.
- A dispute stays with the relevant offer and party. Keep the reason,
  source and route to a new independent check ahead of choices. An
  earlier receipt excluded from this version needs a separate warning.
  Keep the warnings visible even if the detailed controls are closed.
- A blank move has its own company search, regulator links and first
  estimate. A new estimate starts unlinked. A manual revision starts
  from the version the resident opened. Reading another document starts
  from the new source. Saving a revision keeps the earlier selection.
- Keep **Compare two offers** visible. Detailed terms, checks and removal
  share a disclosure in the guide. The iPhone has a separate removal
  disclosure with the full reference above the button. Both require
  confirmation. A removal can change display numbers.

## Lookup stays apart from independent checks

The browser and phone index the displayed vendor, named carrier and
registration. A leading # plus a positive decimal number selects one
display position. Word fragments can span displayed fields. Both clients
allow case differences, remove combining marks on Latin letters only,
and ignore spaces and simple hyphens when looking for a registration.
Other scripts retain their marks. These broad search rules never
determine whether two parties match, resolve an office dispute, link
evidence or assign payments. A match opens a review.

Search text lives in one dialog or SwiftUI view. It never becomes a move
field, a query parameter, an event, a saved filter, a print label or a
draft. The guide uses a text field with search semantics. Return takes
focus to the first result, with a separate activation to open it. Escape
closes the search outside composition. Dismissal restores the launcher.
The iPhone keeps the query for the return trip from one result, then
discards it on leaving the search.

## Identity and review while another person edits

1. Use a move-local UUID for every action. The guide requires the same
   open book, ordered version IDs, search and numbered result. Jumping
   to a hidden offer opens its controls and focuses the article. The
   iPhone checks household, move, position and UUID at the tap. Once a
   detail is open, follow its UUID or show it as unavailable.
2. Saving a written offer can also record a shipment size or a connection
   to the [shortlist](shortlist.md). The store returns the first event's
   stream ID. After dismissing the editor the app opens that exact offer,
   even when the newest entry differs. A successful save followed by a
   failed refresh prompts a reopen instead of a repeat submission.
3. Show the current and projected versions, dates, payment credits,
   company warnings and changes to the moving method. A Timeline booking
   takes priority. Without one the phone can also have the move's original
   pickup window. Clearing the reference leaves the moving method intact.
   A change from rental to a mover does not cancel the rental.
4. The phone builds a temporary **OfferChoice** over the current board
   and a copy with just the proposed plan. Use the same date conflicts,
   handoff checks and receipt accounting as the main move. Recompute
   inside the SQLite write. Reject a changed plan, changed credits or
   checks, a deleted or renumbered selection and a proposal. Packing a
   chair by itself does not block this decision. Store one ordinary plan
   event, preserving packing, priority and preferences.
5. The guide has no concurrent household sync. Require the same open
   book on submission and a valid target in its original position.
   Opening a different copy invalidates the review. The form changes
   only the planning selection and, if needed, the moving method.

## What we tested

B1239–B1264
were written against 76de4ae. Count forward keyboard stops in freshly
rendered Movers markup after the heading. Skip the children of closed
disclosures except their summaries. “Before” counts controls before the
selected article. “Check” and “Revise” count through the target itself.

| Fictional history | Before, old → new | Check, old → new | Revise, old → new |
| --- | ---: | ---: | ---: |
| Family | 14 → 2 | 18 → 5 | 30 → 7 |
| Four bids | 63 → 3 | 66 → 5 | 78 → 7 |
| Delivery | 15 → 3 | 20 → 5 | 29 → 7 |
| Four bids expanded to 40 | 639 → 3 | 642 → 5 | 654 → 7 |

The 40-offer stress case appends copies with new IDs and links each
to the preceding entry. The regression tests also expand the delivery
example to 40 so the selected agreement is older than the newest entry.
These are control counts. No resident timing or usability study took place.

- After building the guide, run `node --test kit/test/offer-desk.test.mjs kit/test/bundle.test.mjs`.
  Test an unavailable result, an older check, a first estimate, identical
  prices, empty search, a proposal, a refund and terms with no total.
- Run **OfferIndexTests** against the same [45 searches](../../schemas/vectors/offer-search.json).
  Use **OfferChoiceTests** in HomerData to interleave another person's
  entries between opening the review and writing it. Verify original
  receipts and a one-event plan change. Verify the actual ID returned
  by a save with a measurement.
- In desktop Safari at 320 × 600, **Try an example → Check a delivery
  bill → Movers** took 29 forward Option-Tab steps to revise before
  the change. In the rebuilt guide, five reached the company check and
  seven the manual revision of #2. The editor opened as a proposal.
  Search for #12 found nothing. #1 focused the earlier estimate. The
  switch preview showed $250 and $200. Cancelling kept #2 and returned
  focus to the selection button. Confirming switched to #1.
- The simulated dialog cancel passed while Escape inside Safari's
  search input failed twice. Added real keydown coverage and a separate
  composing case. Rebuilt and verified one Escape returned focus to
  **Find an offer** for both an empty and a populated field. Reopening
  showed no old query. Also reviewed static Safari renderings at 320,
  375 and 1024 CSS pixels with an unbroken company name, missing price,
  40 versions and the search and selection sheets.
- Run the [device exercise](../testing/ios-rehearsal.md#return-to-an-offer).
  The desktop tests do not establish touch, VoiceOver or live sync behavior.

## Long histories in the offline guide

**Movers → Find an offer → #2** reaches the second recorded version
whether two offers are present or 40 are present. The same numbered target works from
a comparison, company, new revision and the dispute review. The guide
keeps each heading, price, role, identifier, named carrier, revision
count and any receipt warning on the page. A disputed record keeps its
own link to the earlier evidence. This is important when two revisions
quote the same price but the payee or carrier has changed.

Above four versions, **Review offer #…** is the only disclosure on an
ordinary older article. Its first caution stays printed on the screen
above the disclosure. Opening it builds any additional cautions and
the same actions and records as a shorter history. An expired check
can change which caution is first. Suppress a duplicate only when the
text actually on screen matches the new first caution. **Compare all**
and **Full comparison** open the entire terms table, including the
stated prices, separate charges, exclusions and gaps.

### Lifecycle and recovery

1. The selected offer is fully present. When nothing is selected the
   newest entry fills this role with a note about the selection.
   Older versions use native disclosures. They never store field edits.
   All form editors are separate.
2. A native toggle opens or empties one section. A direct jump loads the
   contents immediately, then moves focus. The browser can deliver the
   notification later without replacing the new controls. Closing the
   section discards the detail nodes. Reopening starts with the inner
   history closed.
3. On an ordinary edit, restore open disclosures in document order.
   Rebuild the parent before trying to find its inner history. Only
   current IDs qualify. Changing tabs resets this list. Each render has
   its own control registrations. Require the open book, current ID
   order, live panel, current buttons, exact arguments and an available
   target before acting. Guard delayed notifications the same way.
4. Printing always uses the [separate print review](printing.md). Neither
   expanding the table nor selecting a version authorizes a print job.
   A lookup never changes the selection.

### Measurements at B2032

The scenarios
extend the two public exercises. The table uses fixed March timestamps
from [the repeatable cases](../../kit/test/long-offers.mjs) on both
e42eac9f and the updated code. The initial exploratory measurement
used the current day, which changes the number of bytes in date labels.
The markup sample runs from inside the desk wrapper through the end of
the returned page. Stops count links, buttons, summaries and form
controls outside closed details after their summary. These counts
exclude the focusable scrolling table wrapper and page navigation.
They don't describe a physical keyboard traversal.

| Exercise | Versions | Initial bytes before → after | Controls before → after | Stops before → after |
| --- | ---: | ---: | ---: | ---: |
| Delivery | 2 | 26,490 → 26,495 | 52 → 52 | 32 → 32 |
| Dispute | 4 | 52,409 → 52,414 | 92 → 92 | 39 → 39 |
| Delivery | 5 | 51,133 → 21,355 | 101 → 44 | 39 → 36 |
| Delivery | 12 | 107,872 → 27,400 | 213 → 51 | 53 → 43 |
| Delivery | 40 | 335,064 → 51,648 | 661 → 79 | 109 → 71 |
| Dispute | 40 | 410,876 → 79,458 | 741 → 118 | 148 → 110 |

The 40-version cases initially contain one detailed workspace and no
table cells. Opening the table supplies all 880 or 1,000 cells. All 38
disputed rows keep an immediate action even when nothing is expanded.
Opening everything at once still incurs the cost of that detail.
The gains apply to the initial list and a resident working on selected
records. No device memory or elapsed-time claims follow from byte counts.

Run `node --test --test-concurrency=1 kit/test/long-offers.test.mjs kit/test/history-flow.test.mjs`
at the repository root. The second file runs the compiled script with
a [test adapter](../../kit/test/history-adapter.mjs) for clicks, disclosures,
forms, print and focus calls. It includes a switch to another move with
reused IDs. The structural checks also run on the collapsed list and a
fully open example. Test with a real browser, keyboard and screen reader
at 320 CSS pixels. Reopen #2 and #12, change a price, cancel a selection,
then check that the search, warning, comparison, printed terms and current
selection all refer to the intended versions.
