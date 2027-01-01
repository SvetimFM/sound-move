# 0014. Reviewing a quote from more than one phone

Proposed on 2026-12-27. Implements B397–408.

## Context

One person may have the source PDF and a local suggestion while another
sees a number missing from an earlier reading. New versions can reorder
a breakdown. Two household members may correct the same field offline.
The order in which their changes sync says nothing about the amount the
mover actually wrote.

## Decision

Keep the latest model reading and human entries separately on the document
stream. Use the [review event](../../../schemas/events/QuoteFigureReviewed.schema.json)
for new human price and measurement decisions. The event refers to a single
original document and the reading open at the time. The source and actor
must be human for the decision. A local model reference can supply additional
provenance. The app rechecks the exact snapshot in the write transaction.

* A `record` contains one complete checked value. An `omit` has a null
  value. A fresh line uses a command-specific key, so a retry cannot append
  the fee twice. Each edit lists the decision IDs then visible for the same
  field. An unrelated field cannot supply that history.
* Read the remaining answers after removing those explicitly replaced.
  Two spellings of the same signed amount and label can agree. If the
  answers disagree, compare the distinct values with the page and enter
  the current answer again. An unseen independent edit can reopen it.
  A lone replayed resolution still needs the decisions it refers to.
* Keep totals and individual prices separate. A disputed measurement
  cannot scale a price. A disputed charge cannot participate in a sum.
  A missing total leaves the planning scenario unavailable. A previously
  generated message or signed agreement stays historical.
* A `check_list` applies only to one reading and the exact IDs of its
  visible and historical line decisions. A receipt with missing history
  cannot qualify a partial list. Require this check for an old unverified
  list, a possible duplicate among additions, or an earlier correction
  missing from the current rows. Disclose earlier mismatches. A fresh
  reading can account for an earlier edit only once per matching label,
  signed amount and occurrence within the earlier reading.
* Retain at most 500 active lines in a calculation. If two writers cross
  the limit, allow review and omission without a sum. One decision can
  refer to at most 3,000 entries. A record that cannot be represented
  within the contract cannot be silently shortened.

## Alternatives considered

Last-write-wins can conceal a disputed price. Attaching a correction by
position alone can reverse a credit after reordering. Replacing the entire
breakdown in a new document on every edit duplicates source material and
makes independent changes difficult to reconcile.

## Consequences

Migration 29 replays existing document subjects that have a quote reading.
The private cache accepts both the old dictionary and the reviewed form.
Older edits have no dependency information. Keep their existing chronological
behavior among themselves, ignore automated numeric confirmations and let
a new human review supersede the old entries. The history and review
receipts share the document’s deletion boundary. Changing a reviewed
number makes that decision household data and can sync it. A reviewed
entry never edits the PDF, requests a new model run or contacts the mover.

Test with `QuoteFigureHistoryTests`, `SharedQuoteFigureStorageTests` and
the [isolated simulator rehearsal](../../testing/ios-rehearsal.md).
Schema support is needed on both devices. Check mixed-version behavior
before distributing a new build.
