# 0024. Confirm the photo that will stay with this move

Proposed on December 30, 2026. Extends [temporary counting](0022-photo-tally.md)
and reuses the [measurement writer](0020-room-scan.md).

## Context

A camera, a saved picture and an online item request have different
consequences. A temporary count needs none of the household’s storage.
A record should survive a device change. Choosing an image from Photos
can involve a long download, interrupted by a lock or a new selection.
The former direct save also left the move blank, even when known.

## Decision

- Count with Quick picks from the camera or Photos on the same terms.
  Keep the existing one-photo session and discard its preview and
  positions on exit. Only the reviewed counts can enter Quick picks.
- Offer **Keep a room photo** separately. Freeze a complete
  `WalkthroughRoom` and require an open move. Limit a provider read
  to 50 MiB within the callback. Check dimensions up to 32,768 pixels
  per edge and 120 MP total. Use the inspection format allowlist.
  Reduce to a 2,048 pixel long edge with the existing metadata removal
  and orientation policy. Validate the encoded result by decoding the
  upright 1,536 pixel preview. Try JPEG from the source if the HEIC
  output cannot be displayed. Release the original after processing.
- [RoomPhotoSession](../../../ios/Packages/HomerData/Sources/HomerData/RoomPhoto.swift)
  handles one callback per source and attempt. A confirmation returns
  the exact reduced file reviewed. Backgrounding without confirmation
  clears the session. Hide the preview while inactive. A confirmed
  save can finish while the UI is hidden.
- [The writer](../../../ios/Packages/HomerData/Sources/HomerData/HouseholdStore.swift)
  reserves a new encrypted file, checks the current household, room,
  records and stage at both writes, and saves with the current move ID
  and the time of the save. Read back the installed image before the
  reservation is released. A rollback uses the same recovery rules
  as a measurement. A matching stored digest already in this room
  blocks an identical copy. This is a byte comparison only.
- Use one [scope check](../../../ios/Packages/HomerDomain/Sources/HomerDomain/RoomPlanAvailability.swift)
  across the gallery, online selection and review. Keep earlier records
  with no move reference readable in the same room. Mark them before
  sharing. Only survey photos and explicitly chosen measurements
  can accompany Find items. Nothing starts selected.

## Alternatives and consequences

A direct save skips the opportunity to spot someone in a mirror.
Keeping all original camera data increases exposure, and trying to
assign every earlier photo to a move would guess at history. A fresh
room edit can require another selection. Photos can still download
from iCloud. Household file sync is separate from recognition.

Use the [device protocol](../../testing/room-scan.md#keep-a-picture-or-just-count)
before release. The in-memory preview gives the composition and
orientation. It cannot establish how every vendor renders color or
that a shelf and its contents are fully documented.
