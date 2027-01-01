# 0015. Correcting pickup and delivery as a household

Proposed on 2026-12-27. Implements B560–579.

## Context

A later page can change the day of pickup. One member sees the picture.
Another reads only the selectable text. Either phone may be offline,
and a model suggestion can exist on just one phone. A disagreement
needs to stay visible even when a message from the mover and an earlier
price check were already saved.

## Decision

Use a single [review event](../../../schemas/events/QuoteScheduleReviewed.schema.json)
on the document stream for the two optional [stop decisions](../../../schemas/common/QuoteStopDecision.schema.json).
Bind it to the household, document and reading, with human action and
document provenance. The wire shape, the command checks and the replay
checks are different layers. A valid shape alone does not establish a
usable answer.

| Input | Meaning |
| --- | --- |
| Null stop | Keep the current history for this stop |
| `record` | Exact day or complete range, with an optional page explicitly linked by a person |
| `omit` | Keep this stop out of new drafts. Both the window and page are null |
| Historical text | Require another check. A string such as “next Friday” cannot become a confirmed calendar day |

Use real Gregorian dates from 1900 through 2199. Only an explicit choice
fills a day. A range requires two different days in ascending order. The
last pickup day must be on or before the first delivery day for both to
enter a draft. The calendar treats a printed date as day, month and
year, with no conversion to the destination time zone. Today uses the
local day on this device.

Validate both entries before saving either. Repeating a saved answer
does not create a new decision for that stop. Require at least one
change. Recheck the exact review inside the SQLite transaction and
check the resulting projection before committing. A page link must
be within the document, at most page 1,000. The app offers the page
visible in the PDF reader. Changing a date drops the link. The
original citation remains separate, and no supplied page number
creates a synthetic highlight.

### Two people working offline

Each decision names up to 3,000 active decisions seen for the same stop.
Reject an unsorted list, duplicate, self reference or reference to the
reading itself. Reconstruct the graph separately for each stop. Check
the entire graph for known readings, missing parents and cycles before
using the remaining answers. Traversal visits each decision and edge
once. The app also sorts IDs for serialization and distinct values for
display. A long run of successive edits normally adds one ID per event.

* A missing predecessor or a cycle holds the stop. It cannot be cleared
  by an unrelated later answer. Re-evaluate when older events arrive.
* An active answer against a different reading requires a new check.
  Migration 30 rebuilds live streams with legacy text decisions from
  the event log. No fresh event, permission or upload is created.
* Equal active answers agree even when they name different pages.
  List all pages the household linked. Distinct answers, including
  one explicit omission against one day, keep the stop out of drafts.
  Resolving them replaces only what the person saw. An unseen third
  answer can reopen the question.
* Two independent changes can be consistent in isolation and
  impossible together. Keep both entries available to correct and
  hold both out of drafts. Accept a revised pair in one operation.

### Drafts and existing commitments

A new draft takes the usable dates from `QuoteSchedule`. A household
answer has no model span. Keep a short-lived `QuoteDraftSource` for
the open editor, the approval and the questions draft. Revalidate it
before saving. Repeating a prior value after a change or a new reading
with identical text still needs another look. An unrelated saved message
does not invalidate an offer. A selected offer, separately booked delivery
and the move calendar retain their existing values. An offer saved as a
separate record can survive deletion of the PDF.

## Alternatives considered

Using the most recent timestamp could conceal independent corrections.
Saving a pair on every edit would replace a delivery the person never
reviewed. Reusing highlighted text as a page reference would suggest
evidence the person may never have seen.

## Consequences

Date decisions become household data and can sync with the document.
Its deletion covers its decisions. Neither a successful replay nor a
page number proves a booking or the integrity of an untrusted device.
A broken history needs recovery. This version deliberately has no
“force overwrite” action for unknown predecessors.

Exercise `QuoteScheduleEditTests`, `QuoteScheduleFormTests`,
`QuoteStopReplayTests`, `SharedQuoteScheduleTests` and
`QuoteDocumentReviewTests`. Run the [UI rehearsal](../../testing/ios-rehearsal.md#two-people-check-the-pickup-date)
and signed two-device checks separately. Check mixed app versions
before distribution, including an older reader receiving a new event.
