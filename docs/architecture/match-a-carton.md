# Match the physical carton

A printed number is a convenience. A QR label identifies one record.
Neither one establishes which items are inside or settles a condition
report. See [Find a box or piece](find-a-box.md).

## Two labels both say 7

1. In the manifest, compare the records. If a label has a QR code,
   use **Find a box or piece → Read a Homer label**. Tap the code on
   the carton you're holding. That lookup never records a handoff.
2. Open the box record. Use the room, photos or contents to check
   which box you have. A position such as “record 2 of 3” only
   distinguishes rows on this screen. If you cannot tell, go back.
3. **Review a new number for this box** shows both numbers, the room,
   description, linked items and the checks on the carton. Confirm
   the physical match before changing the number. No particular
   record is chosen in advance.
4. Write the new number on that carton or print its new label.
   The old QR still identifies the same box. Mover stickers, item
   assignments, photos, packing and condition stay attached.
   Another carton with the same number may still need attention.
5. If the problem is damage, a missing carton or a changed handoff,
   open the condition form. A repeated number requires an explicit
   match. It never requires a printer. One-tap list receipt and bulk
   inspection of contents are unavailable while the number is shared.

## Numbering and durability

`BoxManifest.numbers` is shared by the carton's creation form,
`BoxLabelPlan` and `BoxRelabel`. Prefer numbers above the highest
current one. At 9999, fill unused numbers from the bottom. If a
complete plan cannot fit, show that before creating any boxes.

The manifest compares **all** live records with the same number.
`BoxRelabel` rechecks the selected ID, the other IDs in that group,
the proposed number, the move and the facts on the preview. A
`box.corrected` event changes only the chosen number. The writer
checks that the projection actually took the change before returning
a replacement label. A local correction and remote sync use the same
event stream. Offline devices can independently choose the same new
number. The next read then shows the conflict again. No global
reservation or connectivity is assumed.

The manual form gets a number in the write transaction. An edited
packing plan has already shown specific numbers. Its writer rechecks
the numbers, room, stage, item eligibility, group membership, warnings
and any existing model request before committing the plan in full.
A carton description uses the same 500-character and access-code
checks whether it came from a packing session or direct entry.

## Handing over boxes

**Record handoffs by QR or number** opens without asking for camera
access. Choose the handoff and who handled it. **Start label camera**
in single-tap mode, then tap a highlighted Homer QR code to record that
carton now. Seeing a label alone never records it. With **Collect
several before saving**, successive detections prepare a private list.
A repeated identity adds nothing. Two cartons with different IDs can
have the same printed number.

**Add by printed number** pauses the camera and always uses a review
list. It works with denied permission, an interrupted batch or no
camera. Only the complete number on a Homer label is a match. A mover
sticker, a QR, a partial number and a list of IDs are different inputs.
The comparison shows every matching record. Only a physical match
can select a shared number. Indistinguishable room and description
pairs need a QR or a closer look in the manifest. For a shared number,
the writer compares the full group again, including unselected records
that helped distinguish the chosen carton.

[Apple’s VisionKit scanner](https://developer.apple.com/documentation/visionkit/scanning-data-with-the-camera)
needs device support and camera access. `LabelScanFlow` binds permission,
availability and incoming reads to the current attempt. An old reader
cannot supply data after pausing, backgrounding or changing modes.
The read-only finder and mover sticker use the same camera lifecycle.
Sticker suggestions preserve leading zeros and still require review.

**Review** pauses collection. Check the cartons and remove any caught
by mistake. The point and person stay fixed until the batch is saved
or discarded. Changing the list clears confirmation. Backgrounding
the app pauses collection. The confirmation time applies to every
carton in the batch. Raw camera frames, QR strings and coordinates are
absent from the handoff events. The optional online packing camera is
a different, separately authorized feature.

A generic scan cannot undo an unresolved loss, replace a damage
report, reverse an explicit hold or repeat a completed handoff.
Open the condition form to review a correction. Checking a later
point requires no fabricated earlier entry. A carton check never
counts its contents. The manual form uses the same rules.

`BoxHandoffIndex` matches live, origin-scoped IDs. `BoxHandoffs`
holds the selected projections in memory. Both the single-tap and
batch paths rebuild the checks in a SQLite transaction. An intervening
stage, carrier, room, number, custody, contents or condition change
can stop the whole batch. Each `box.custody_recorded` still gets its
own event and device history link. Database failures roll back the
events, projection rows and outbox together.

## Keep the choice made at camera start

The first label can arrive after a different window changes the move.
The screen previously checked a pending batch on refresh. With no
pending batch, it could start a handoff on the new stage using a
reader opened on the old one.

The [reader](../../ios/Packages/HomerDomain/Sources/HomerDomain/BoxHandoffs.swift)
keeps the camera attempt with the current stage, plan, carrier,
person and handoff. A change to any of them pauses it. This also
covers changes while permission is pending. The next attempt needs
a deliberate start. A separate check inside the writer protects
the interval before an updated board reaches the display.

The [camera delegate](../../ios/Homer/Support/BoxScannerView.swift)
reports whether it saw an automatic detection, a tap on a QR or a
sticker reading. An update cannot give a controller a new attempt
or mode. The panel checks the input against the attempt, and the
handoff reader checks the current choice again. A repeated automatic
detection cannot become a single-tap save.

An unrelated new carton leaves the reader available. The current
index must still agree with the pending rows before more are added.
The checks apply after a local update. A second phone that remains
offline may not have that update yet. Try the [two-device
exercise](../testing/room-scan.md#keep-the-first-label-in-the-right-move)
to check visible behavior separately.

## Verification boundary

See `LabelScanFlowTests`, `BoxLabelTests`, `BoxHandoffTests`, `BoxLabelStorageTests` and
`BoxHandoffStorageTests`. These use synthetic QR payloads and actual
SQLite stores, including a deliberately failing eleventh insert.
`SeattleDemoTests` repeats the two taped cartons with a disputed link.
The [physical rehearsal](../testing/ios-rehearsal.md#two-cartons-marked-7)
covers camera framing, printing, permission changes and real sharing.

## Remove a carton

If the printed number is wrong, **Review a new number** preserves the
carton and its history. If only one link is wrong, [check that link](correct-a-box-link.md).
For a duplicate record, confirm the actual carton and any claim evidence
before choosing **Review box removal**. Check the number, room, summary,
mover stickers, records of custody and how many moves use this home.
A shared number requires a separate physical match. Cancel to keep it.

A box belongs to the home. Removing it affects moves from the same home.
It erases the box and its contents history, QR custody entries and mover
sticker history. It breaks the links to inventory and photos. It leaves
the inventory, original captures and independent condition reports in the
household. Check each separately for private details. After erasure a
new lookup cannot find the box. A recipient still has any copy already
shared. A [helper list](helper-handout.md) needs fresh review.

`BoxRemoval` binds the review to one active household, box and move. It
compares the affected routes, phase, collision group, projection, room,
linked items, photos and event IDs. A second scan with the same visible
value changes the history. A cloud acknowledgment of an existing event
does not. The observation can stop a stale review early. The authoritative
comparison runs in the SQLite writer before the marker is appended.
That transaction verifies the marker and the removal of reviewed history,
checks that independent reports survived and queues cloud cleanup. The
existing deletion path suppresses replay of late events. A local-only
household needs no running sync service. Other devices must sync to see
the effect.

For B977–984
run `BoxRemovalTests`, `BoxHandoffStorageTests`, `SeattleStickerTests`,
`BoxFinderStorageTests` and `BoxLabelStorageTests` in HomerData.
Use [the staged removal rehearsal](../testing/ios-rehearsal.md#review-box-removal)
for user controls and device behavior. Host tests cannot verify a real
CloudKit transfer.
