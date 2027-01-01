# 0016. Belongings brought home separately

Proposed on 2026-12-29. Implements B1357–1404.

## Context

A household member puts a camera in a car. It could still be in the car,
back at the old home or already on the kitchen counter. Earlier clients
could put the camera on the shipment by saving an unchecked delivery
note. A loss recorded that way could reach a claim. Existing files may
contain genuine reports alongside this contradiction.

## Decision

Keep the original pickup observation. A household can record one of
three separate decisions on that particular pickup.

* **Here** confirms the whole line at the new home. Ask for an exact
  count for a group. Keep the underlying quantity and any estimate.
* **Apart** withdraws the home confirmation. Keep the line off the
  shipment. Suspend its room details and care reminders. Preserve the
  private history so the household can review or erase it.
* **Shipment** restores the line to the expected load. A resident must
  separately report a pickup or receipt. Retain any actual handoffs,
  checks, loss reports, remedies and submitted state.

A carton check never confirms the individual pieces linked to it.
Review a repeated box number before saving. The household’s decision
is never a new photograph, scan, handoff by the carrier or payment.
An ordinary observation cannot take the place of this review.

A receipt or later custody check alongside a retained pickup is a
conflict. Show both facts. Include the actual shipment evidence under
review, suspend any personal confirmation, block claims from that line
and withhold a whole-load bill comparison. An explicit shipment
decision can resolve the conflict. Keep the option to remove a wrong
report after reviewing the effect on its dependents.

### Native record and sync

Use a [move entry](../../../schemas/events/MoveSeparateRecorded.schema.json)
on the existing household stream. Identify the move, kind of line,
subject, pickup, expected quantity and choice. Each decision references
all current versions reviewed for that pickup. A server receipt alone
does not change what was reviewed. On write, compare the active
household, route, stage, plan, line, linked cartons, effective stickers,
home history and relevant evidence again in the database transaction.
Verify the resulting projection before committing.

Index events by typed subject. Reduce the active pickup’s history by
subtracting referenced versions. Two independent versions require a
new household review of both. A missing predecessor suspends the
decision. Neither physical arrival order nor sorting a pair of IDs can
decide whether something is home. A different quantity requires fresh
review. A later pickup has its own history.

An individual decision cannot be removed to expose an older answer.
Removing the pickup removes its dependent decisions. Include the
inventory subject and pickup in privacy dependencies. Honor the same
tombstones for late records and household deletion.

### Portable record

The [version 9 file](../../../schemas/common/SeattleSeparateFile.schema.json)
adds a nonempty sequence of personal decisions. Use the lowest earlier
version that fits when there are none. The offline guide has one editor
and no merge. Use review order and validate every reference, count and
transition before replacing an open move. Version 9 permits an empty
walkthrough list. A personal check can support an item placement even
without a delivery observation. Opening an older file never invents one.

On import allocate fresh identities for each subject, pickup and
decision. Rebuild the previous-version chain separately for each
pickup in file order. Keep the original occurrence times and mark
the import source. Both plain and protected copies pass through the
same checks. The guide has no new persistent storage.

## Alternatives considered

A received flag would conflate the truck and the home. Treating all
earlier off-load notes as proof of arrival would place possessions
where nobody had seen them. A mutable location field would lose
corrections and conceal disagreements between phones.

## Consequences

Personal arrivals count in home inventory and reviewed future moves.
The carrier list and crew printout stay scoped to the shipment.
Users of older clients need this edition to open version 9. A device
waiting on a missing record may need to finish syncing before review.
[Shared histories](../../../schemas/vectors/separate-arrival.json) pin
the shipment and home counts across both clients.
