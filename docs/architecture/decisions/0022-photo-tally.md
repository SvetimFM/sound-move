# 0022. Use a room photo as a temporary counting aid

Proposed on December 30, 2026. Applies to [Quick picks](../../../ios/Homer/Features/RoomQuickPicks.swift).
See also [printed lists](0021-printed-inventory.md).

## Context

A renter may already have a picture of the dining room and be away
from home. Two chairs look alike. Some people cannot aim at a small
object. Picking a photo should not require turning on recognition,
keeping a new copy in the move or starting over on a hand count.

## Decision

- Ask for one image through Photos after **Count in a photo**. A
  selected asset may need iCloud. Limit reads to 50 MiB, 120 MP and
  32,768 pixels per side. Use the upright inspection preview with
  at most 1,536 pixels per side. No label or quantity comes from a
  machine, and no coordinate identifies a person or household.
- Start without a selected type. Keep the same suggestion set as the
  parent picker. Preserve an existing label and its size or fragile
  edits. For new groups use the current item language. Manual rows
  remain separate even if their names match.
- [PhotoTally](../../../ios/Packages/HomerDomain/Sources/HomerDomain/PhotoTally.swift)
  holds one original draft plus the proposed changes. A tap is in
  the fitted image’s own coordinate system. Keep only normalized
  positions. Reject taps closer than 28 display points to a prior
  mark at the current scale. This check cannot identify the same
  object in another shot. **Add one** gives an equal count without
  needing a position. Numbers identify additions within this photo.
  Undo and removal cannot cross the original quantity. Keep at most
  96 additions and apply normal room limits first.
- [The session](../../../ios/Packages/HomerData/Sources/HomerData/PhotoTallySession.swift)
  has no storage or request client. A ticket identifies the current
  selection. Leaving a review invalidates its use button. New images
  get distinct tickets. Require the original room, move, household,
  open stage and draft on transfer. Drop the reference, picture and
  positions on background, cancellation or successful use.
- **Use counts in Quick picks** returns to editing. Only the ordinary
  [room review](../../../ios/Packages/HomerDomain/Sources/HomerDomain/QuickRoomReview.swift)
  can add records. Unapproved counts, the original photo and its marks
  never become evidence of ownership, pickup, packing or delivery.

## Alternatives considered

A saved annotated photo could reveal additional belongings or
documents. A recognition request would introduce a spending and
privacy decision before the resident could count. The one-picture
limit keeps overlap review and deletion understandable.

## Consequences

The photo remains in the resident’s library and can sync under
Photos settings. Choose a downloaded copy to work offline. The
device picker and decoder may use their own transient buffers. Saved
quantities can later sync or be exported like any other inventory.
Count a packed box once. The tool cannot detect repeated pieces
across different photos. [Verify on devices](../../testing/room-scan.md#count-in-a-photo)
before making claims about usability or privacy.
