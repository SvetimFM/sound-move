# 0021. Check a printed inventory on the phone

Proposed on December 30, 2026. Extends the ordinary room list,
[service controls](0012-cloudkit-and-service-controls.md) and
[room scan choices](0020-room-scan.md).

## Context

A printed list may be quicker to check than another walk around the
house. Some residents have no LiDAR, no network and a page that also
lists an address, account number or door code. In an ordinary typed
list, a line without a quantity can mean one. A missing printed count
may be a read error. It needs a decision.

## Decision

Offer one column of printed items from the camera or a photo. Explain
the device boundary before requesting access. The camera returns
bytes to the app. The picker supplies a temporary file from the
system. Photos can fetch the original from iCloud. Selecting a file
does not grant Homer general access to the library.

1. [PrintedPage](../../../ios/Packages/HomerData/Sources/HomerData/PrintedPage.swift)
   uses the existing bounded image decoder. Allow JPEG, HEIC, HEIF
   or PNG up to 50 MiB and 120 megapixels, with no side over 32,768
   pixels. Read the first image. Use the same upright thumbnail
   (at most 2,500 pixels per side) for preview, reading and comparison.
2. After **Read on this device**, run
   [Apple Vision](https://developer.apple.com/documentation/vision/vnrecognizetextrequest)
   in accurate mode with available English and Spanish recognition
   languages. Turn off spelling correction. One recognition runs at
   a time. A timeout lets the person continue after 20 seconds.
   The underlying framework can still hold the image until it returns.
   An operation token prevents a late result from opening a prior page.
3. [PrintedList](../../../ios/Packages/HomerDomain/Sources/HomerDomain/PrintedList.swift)
   accepts up to 48 observations. Reject oversized pages as a unit.
   Keep a restricted item name and a leading integer when present.
   Reject obvious contact, payment and access instructions, dates,
   punctuation used by formulas, control characters and digits in
   labels. These English and Spanish checks can miss a name or
   discard legitimate product names. This is a convenience filter.
   Never rely on it to sanitize sensitive paperwork.
4. A confidence below 0.8 prompts a manual count. The threshold is a
   product choice with no calibrated claim about accuracy. Missing
   quantities always require input. Keep every row off by default.
   Invalid corrections preserve the prior selection. Compare each
   row with the crop or full page. Duplicates are separate choices.
   Printed order depends on Vision’s reading order.
5. [PrintedListSession](../../../ios/Packages/HomerData/Sources/HomerData/PrintedListSession.swift)
   checks the move, household and origin again before handoff. Drop the
   unsaved page on reset, dismissal, loss of ownership or background.
   The editor replaces the previous source only on a successful
   transfer and keeps the chosen room. Check the normalized text
   through the existing parser, including type, count and disposition.
   Save only through [RoomListReview](../../../ios/Packages/HomerDomain/Sources/HomerDomain/RoomListReview.swift)
   and its transactional duplicate and freshness checks. Explicit
   user edits in that editor follow the ordinary list rules.

### When a number could identify a row

On a personal inventory a high-confidence reading of `77 Dining chairs`
can describe row 77. The quantity might be `4` in another column. An
isolated digit can be unsuitable for display and still change whether
we should offer a shortcut.

Keep the [normalized Vision boxes](https://developer.apple.com/documentation/vision/vndetectedobjectobservation/boundingbox)
only during processing. Compare each visible line with every observation,
including a skipped price or code. If at least half the height of the
shorter band overlaps, ask for a typed quantity. A missing close-up
also requires typing. Keep only a concern flag, the existing item crop
and a temporary scroll position for each accepted row. Do not copy a
neighbor’s words into a warning.

Require a count for every item on pages with recognized English or
Spanish column headings. Treat three or more consecutive bare numbers
in an uninterrupted sequence as possible list numbering. An explicit
multiplication sign breaks that sequence. The details are product
choices to test. Bad lighting, split or missing readings, skew or a
short list can still conceal a column or a number. Two obvious counts
may also happen to precede a third. Keep the original in view. An offer
always requires a typed quantity, even without a warning.

In the correction sheet, **Read across the page** opens the existing
strip viewer on demand, near the observed center or at the top if there
is no reliable position. The image may show an adjacent row. Use the
slider or step buttons to adjust. The position, zoom and temporary
image do not enter the list. Manual typing remains available when a
name or count is missing altogether.

### When the picture is readable but the service is unavailable

Allow clockwise turns before recognition. Each successful turn makes a
new page identity. A stop keeps the preceding preview, including when
a pending recognition outlives the stop. Only the explicit **Read on
this device** action can start recognition. For a scan with automatic
edge adjustment, see [the document camera](0025-document-camera.md).

**Type from this page** opens the same temporary picture at a movable
strip. Increments of five overlap even on a thin receipt. Keep the last
position in memory. On correction, return to that entry’s own position.
An open draft excludes other edits. Check its page, revision and ticket
before accepting a name or quantity. Never copy the last count into a
new field. Removing the last manual entry on a page with no readings
restores the preview.

A manual entry requires an explicit count from 1 to 500 and the same
name and parsing checks as a correction. Allow up to 48 checked lines
across both sources. Include checked readings in recognition order, then
typed lines in entry order. Repeated names stay distinct until ordinary
duplicate review. Typed text is an explicit choice. It has no recognition
confidence or detected quantity. The picture, viewing position and
temporary identifiers never enter the list. See [the manual exercise](../../testing/room-scan.md#type-from-the-page).

## Alternatives considered

An automatic import could count a misread line or mistake a title
for an item. Uploading a page could disclose incidental information.
Asking for an existing PDF would exclude residents with only paper.

## Consequences

No camera roll write, new document, gateway call, stored detection
text, photo attachment, sync blob or special inventory record comes
from reading a page. Explicitly saved rows follow normal household
storage, export and sync settings. Apple services can hold their own
temporary files. The source photograph in Photos remains there.

Multi-column sheets, complex labels, existing moving box numbers,
handwriting and PDF estimates need another path. Enter these by hand,
choose an existing supported list file or use the document workflow.
[Check both languages on hardware](../../testing/room-scan.md#read-a-paper-inventory)
before advertising recognition. A successful unit test with supplied
readings cannot stand in for a successful scan.

## Comparing an offer

The [comparison route](../compare-inventory.md#check-a-photo-against-the-right-offer)
opens the page review for exactly one offer. Scan one page, take a
photograph or choose an existing one. A user can type beside the page
without running recognition. On this path detected names are suggestions
and counts always start empty. A five-digit row number is as unsuitable
as a two-digit one. Skip an ambiguous row entirely and check the rest of
the proposal for exclusions, duplicate totals and optional work.

The purpose is fixed for the session. `finish` cannot send this list
to the home. `finishOffer` requires the pending confirmation, an unchanged
comparison draft and its original version. Revalidate the lines against
the receiving grammar. Clear the image and temporary edits on close.
Return editable text only. The separate review, approval and save protect
typed quantities already in the offer. A saved comparison follows the
usual household rules. No automatic reading, evidence link, new document,
new inventory or price correction is inferred from these entries.

[Exercise both languages and both clients](../../testing/room-scan.md#check-an-estimate-on-paper).
A supplied reading exercises the confirmation path. Camera quality and
recognition still need measurements on real devices.
