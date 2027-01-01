# 0017. Address reminders in a shared household

Proposed on 2026-12-29. Covers B1441–1496.

## Context

A general reminder used to stay checked when a destination changed.
One person may start a review while another is offline. A record
of the people left behind, a request for protection or the identities
of a household's senders could expose people to harm.

## Decision

Keep one task, `address`, plus three optional broad checkmarks. A
whole check, a set of reviewed steps and no mark are distinct. Only
the resident can save or undo progress. Route choices, individual
senders and help panels exist only in an open review. The printed
list is always blank. There is no service request or account link.

A portable copy with individual steps uses
[SeattleMailFile](../../../schemas/common/SeattleMailFile.schema.json).
Retain prior file versions for moves without that detail. A phone
import creates a new household move with its own context. Never use
a copied decision to update another move.

Append a [MoveMailReviewed](../../../schemas/events/MoveMailReviewed.schema.json)
entry with a binding to this trip, the whole flag, reviewed steps
and the IDs of every visible version it replaces. A read of the same
context validates the graph. Unresolved siblings leave the reminder
open. A new decision must name all of them. Missing parents and
cycles block a save. The store validates the exact base again
inside the transaction and checks that the event took effect.

A changed site or influential date reopens the reminder. If deleting
a decision or date could expose an old check, append a general
reopening marker in the same transaction. The marker has no copy
of the deleted content. The same transaction may also reopen the
overnight bag, with a separate event identity.

## Alternatives considered

* A direct link alone misses the roommate, sender and unexpected
  order cases. A form that accepts the new address creates an
  unnecessary record of the user's intended destination.
* Three generic task keys can combine independent work into a
  completion nobody saw. Choosing the newest timestamp can hide
  a deliberate undo on a device with a slower clock.
* Invalidating progress on every change would make recording a
  box or paying an invoice reopen unrelated work.

## Consequences

A broad check is still household information. It can sync and
appear in activity. Files written to disk need separate care and
earlier readers may not open v10. A missing event can delay editing.
The paper list and official contacts remain available. New event
support must ship to participating phones. Test version skew and
actual account changes before enabling a shared release.

[Implementation, public references and evidence](../address-changes.md)
