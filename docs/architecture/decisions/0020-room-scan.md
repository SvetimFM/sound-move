# 0020. Choose what to keep from an Apple room scan

Proposed on December 30, 2026. Extends the capture brief
and [service controls](0012-cloudkit-and-service-controls.md). For
weight estimates, keep the [existing evidence rules](../scan-weight.md).

## Context

A renter can see a sofa, two matching chairs, a rented stove and a
staircase in the same room. Only one chair is moving. A confident
classification says little about ownership. Losing an internet
connection should have no effect on measuring it.

The earlier implementation discarded Apple’s two error arguments,
assumed a normal finish, persisted every measured object and the room
layout, and committed a capture before it wrote a review. A later
failure could queue an unwanted file for sync without a usable review.

## Decisions

1. Use [RoomPlan](https://developer.apple.com/documentation/roomplan)
   on devices that actually report support. The screen requests camera
   access after a resident starts. The permission prompt can briefly
   obscure the screen. Wait for both permission and foreground.
   Recheck both before constructing the view. Apple exposes the
   [capture session](https://developer.apple.com/documentation/roomplan/roomcaptureview/capturesession)
   as an implicitly unwrapped optional. If none is available, offer
   a new attempt or directions to manual counts. The caller keeps
   the started session through teardown. Never read it a second
   time to stop. The gate holds no lock during UIKit construction.
   A cancellation during that step discards the result.
2. Keep one [gate](../../../ios/Packages/HomerDomain/Sources/HomerDomain/RoomScanGate.swift)
   per live camera. An explicit finish requests stop once. Require
   both [processing permission](https://developer.apple.com/documentation/roomplan/roomcaptureviewdelegate/captureview%28shouldpresent%3Aerror%3A%29)
   and [processed output](https://developer.apple.com/documentation/roomplan/roomcaptureviewdelegate/captureview%28didpresent%3Aerror%3A%29)
   with no error. An attempt token protects the main actor from
   callbacks already queued at dismissal. Leaving a live camera stops
   the attempt. Backgrounding forgets any unsaved selection. Allow
   45 seconds after Finish before offering a retry. This is a product
   choice, subject to hardware testing.
3. Keep [only rounded, known fields](../../../ios/Packages/HomerDomain/Sources/HomerDomain/RoomSurvey.swift)
   in memory. Measure in meters and convert once. State the order of
   the displayed dimensions. Suppress fixed features. Offer uncertain
   objects, storage and appliances unchecked. Keep two objects separate
   even when names and sizes match. Count omissions before showing the
   selection. A dimension that rounds to zero, exceeds the contract
   maximum or produces an unusable item estimate is excluded. The
   limit is 64 usable objects and 64 usable surfaces, independently.
4. Require at least one object. The layout switch starts off. With it
   on, the rounded floor estimate, tallest retained wall height and
   retained wall or opening sizes accompany the selected pieces.
   Where a wall could not be measured, a legacy zero height means
   unknown. Homer does not retain raw RoomPlan data, AR frames,
   transforms, identifiers from Apple or a 3D model.

   In a furnished or shared home, **Clear choices** removes every
   piece and turns layout off. Undo can restore the exact set,
   including an explicit layout choice, until the first edit. Keep
   only the indices and layout flag for the current attempt. Require
   the displayed selection and attempt to match before saving or
   clearing. The preview retains the original piece numbers until save.
   These labels do not identify physical chairs across scans.
5. Persist a single [checked transaction](../../../ios/Packages/HomerData/Sources/HomerData/RoomSurveyWrite.swift)
   after **Save measurements** only. Use the existing household key.
   A separate durable filename reservation allows launch recovery if
   the app dies before commit. Recheck the move, room, household,
   existing inventory, prior reviews and sources before reservation
   and inside the final write. Insert the capture event, metadata,
   pending blob and device-local proposal together. Read back the
   review and decrypt and compare the selected summary before commit.
   Recover only an uncommitted file matching our reservation. If the
   app goes into the background during a requested save, direct the
   resident to earlier reviews to check whether it committed.
6. Display the saved record from the room, review or sharing prompt.
   Recheck membership on both sides of the file read. A measurement
   and a count have different lifetimes. Explicit confirmation creates
   the item. The local scan can outlive it. Warn about a removed source
   before sending a measurement. Refresh name matches against current
   items, retaining any additional photographic overlap evidence.
7. A household may sync the capture and its metadata. A later photo
   request or walkthrough starts with sharing this measurement off.
   A person may inspect the exact saved summary before turning it on.
   Existing scans are unchanged and may include more of a room than
   a new minimal selection. Check them before sharing. The latest
   eligible capture is determined by capture time, then its ID in
   stable order. A clock set in the future can affect which is offered.
8. The isolated Debug rehearsal uses a constructed result with the
   same preview, save and review. Never use it as evidence for hardware.
   Release excludes the fixture and its launch arguments.

## Alternatives and consequences

Automatically keeping a room layout would save a switch tap at the
cost of collecting measurements that a furniture list does not need.
Keeping only names would lose dimensional evidence. The smaller summary
supports the resident’s decision without retaining the full capture.

The local proposal database contains selected labels, estimates and
references. The encrypted summary file does not make every local row
a separately encrypted file. Inspect on-device file protection and
CloudKit settings independently. Loading the app on an additional
device can recover a synced measurement without the original local
suggestions. Scanning again creates another record. It does not merge
two views of the same room. Compare likely duplicates before accepting.

The [hardware run](../../testing/room-scan.md) is open. Measure real
errors and verify Apple’s floor and object axes on device before
making any accuracy claim. Do not infer fit, weight, service quality
or mover eligibility from a successful scan.

## What a scan can tell a household

[Object confidence](https://developer.apple.com/documentation/roomplan/capturedroom/object/confidence)
describes the object category. It cannot establish dimensional accuracy.
The [object](https://developer.apple.com/documentation/roomplan/capturedroom/object/dimensions)
and [surface](https://developer.apple.com/documentation/roomplan/capturedroom/surface/dimensions)
vectors describe enclosing boxes. A [floor polygon](https://developer.apple.com/documentation/roomplan/capturedroom/surface/polygoncorners)
can exclude part of the rectangle. The [floor array](https://developer.apple.com/documentation/roomplan/capturedroom/floors)
can include several sections. In a new scan, keep bounds only when one
floor is present and usable. Inspect at most two entries to make this
decision. Picking the first could show just the nearer part of a room.
Summing would require positions, orientation and overlap which Homer
does not keep.

Use `width × depth × height` in that order. The current local mapping
uses object axes x, z and y, and surface axes x and y. These assumptions
need the [physical trial](../../testing/room-scan.md#check-floor-bounds).
Retain individual recorded openings even without floor bounds if the
resident wants a layout. A tallest wall describes the recorded surfaces
only. Zero means unavailable. A stored rectangle from an earlier version
may describe part of a room. Never enlarge it or reconstruct a plan.
The [optional online reader](../ai-layer.md#interpreting-a-saved-room-scan)
must keep these distinctions too.

## Close a move during review

A move can finish on another device without a single room or item
changing. Read the stage and its closure events in the same database
snapshot as [the room](../../../ios/Packages/HomerData/Sources/HomerData/WalkthroughRoom.swift).
The local [inventory period](../../../ios/Packages/HomerData/Sources/HomerData/InventoryPeriod.swift)
uses the move reducer with its stage events and deletions. A closed or
unknown stage blocks new work. A later return to delivery does not
restore permission to continue a selection from before closure.

The checks run on a new photo selection, before using the old one,
when preparing a guided review, on reservation and publish, and at
the write of a saved review. A move-specific proposal needs the live
room at commit. A changed period invalidates the old choice. A fresh
lookup of the stored proposal still allows reading the original scan.
The camera cover and photo sheet watch for a closure independently of
the screen underneath. A photo added during a save does not revoke
that same save. The write still checks the full current room and move.
The period is local. It adds no synced field, analytics, prompt text or
app permission. A device that has not received the closure cannot know
about it. [Check with a second device](../../testing/room-scan.md#finish-a-move-during-review).

## Add up several measured rooms

A new [local proposal](../../../ios/Packages/HomerDomain/Sources/HomerDomain/InventoryCandidateFactory.swift)
uses the mapper’s tenths of feet without rounding each intermediate
result. For three axes on that scale, their product is an integer
number of thousandths of a cubic foot. Apply the same 8 percent
planning allowance to volume and longest side. Multiply the nominal
volume by the low and high category densities for estimated weight.
Divide once at the end of each calculation.

Only use this arithmetic if all three dimensions are between 0 and
100 feet and each converts back to the exact input. Finer dimensions
still follow the original calculation. Existing records, the method,
category confidence, density table and treatment of unknown sizes
are unchanged. No general rounding threshold was added to fit,
billing, equipment or inventory totals. Earlier estimates can still
contain small rounding differences. The figures describe the detected
bounding box. Check the packed dimensions and weight separately.

## Show unfinished reviews beside the total

[Inventory progress](../../../ios/Packages/HomerDomain/Sources/HomerDomain/InventoryProgress.swift)
reads the same confirmed lines as the moving estimate. A line with
a quantity of four contributes four pieces. Moving and undecided
entries count together. Set-aside pieces have a separate count.
A number marked **About** includes an estimated quantity. Box labels
add no pieces. An entry in a room cannot establish that the whole
room was checked. A saved scan alone adds nothing to either count.

A separate [local lookup](../../../ios/Packages/HomerData/Sources/HomerData/UnfinishedReviews.swift)
reads unfinished batches for the active household, origin and move,
using the same source checks as the original room history. There is
one observation for the visible list. Use the room ID to distinguish
equal names. Number the matching rooms in the displayed order and
include their types. The numbers are for that screen only. No new
name, quantity, identifier or status is saved by the lookup.

* Keep the first two reviews visible and group the rest. A link
  carries the existing room, source type, date, summary and identities.
  Leave names of suggested items, notes, images and device buffers
  out of the link. Never count a pending suggestion as a new piece.
* Reopen by batch, room and move. Read the stored review again.
  Recalculate duplicate advice against the current list. An older
  review with no move ID stays in the original room if still eligible.
  A missing reference cannot be replaced by a later scan.
* A decision still goes through the existing review and transaction
  checks. An approved piece can sync as before. The shortcut is local
  and starts no analysis. A stored reference does not prove the file is
  on this phone. [Try restart, deletion and closure](../../testing/room-scan.md#resume-a-review).
