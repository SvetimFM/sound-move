# Count a room by hand

A resident can give Homer a useful first inventory without a camera,
an existing file or an internet connection. A count starts empty.
[Bringing in a list](room-lists.md) and a walkthrough remain independent
ways to work.

## A repeatable apartment

Mel has 237 books, six dining chairs and four cartons of other things
in the living room. The books still need packing. The cartons each
need their own tag.

| What to enter | Review | At the truck |
| --- | --- | --- |
| Book, 237 | One group of 237 | Partial count available |
| Chair, 6 | One group of six | Partial count available |
| Moving box, 4 | Four tagged cartons | Check each carton independently |

This takes **three count fields**. There is no need to name the 247
units individually. With a blank guide and its first room, the direct
path uses **Count a room**, those three entries, **Review list**,
two confirmations for totals and repeated descriptions, then
**Add to belongings**. That is eight form actions when a field entry
counts once. Scrolling, individual keystrokes and corrections vary.
The elapsed time still needs to be measured with residents.

The first result should say **0 of 247 packed**. This says nothing
about who should load the goods. A carton label neither adds an
inventory entry for each thing inside nor confirms the box was packed.
If some books are already included in a carton description, check
whether they are separate inventory pieces before counting them again.

If two chairs need a different destination, split the group before
saving. Change six to four, then add another group of two under a
distinct name. If they travel together but arrive separately, keep the
group and report a partial count at the truck.

## iPhone

- Choose the estimate option and add one room, or open **Quick picks**
  in an existing room. Choosing a different set of suggestions changes
  only the choices on screen. The room at the top stays selected.
- Enter a count, use plus or minus, or add another item. A zero or
  blank on a suggestion removes it. Choose **Review**. Check each
  size, count, label and fragile mark. Edit a line, add another or go
  back to keep counting. A change clears the confirmations.
- Sizes are rough ranges for the entire loose group, based on a
  common packed size. Review the 30% confidence and method before
  relying on them. A large group that exceeds the field bounds must
  be split. Separate carton labels add no volume or weight estimate.
- Loose groups start as undecided. They count toward the rough
  estimate. Decide what will travel in the moving-list review or
  set items aside. Existing transport, payment, packing and delivery
  records stay as they were.

`QuickRoom` uses a room ID and the displayed room details. Two rooms
can have the same name. A standard suggestion increments its own group.
A renamed line is independent. It cannot be overwritten by pressing
the suggestion again. `QuickRoomReview` checks every visible row,
counts the new labels and allocates numbers through `BoxManifest`.
Up to 300 resulting entries fit one save. Each loose quantity can
be 1 to 500, subject to the size limits.

`HouseholdStore.saveQuickRoom` checks the active household, move,
stage, origin, rooms, items and boxes within the SQLite transaction
that writes the new records. Each item has human input provenance
and `packed_size_v1` for its estimates. Each physical carton has
an empty membership list and a distinct identity. A failed insert,
obsolete review or ignored event rolls back the batch. Refreshing
keeps the count and requires a new review. The usual household sync
rules apply after saving.

## Portable guide

**Count a room** is on the starting page and in **Belongings**. Use
the control beside an existing room to keep its name. A common
description can cover several boxes. Edit any one after expansion.
The guide assigns a number to every line, including a group of loose
items. iPhone’s native picker numbers only cartons. A guide label
and a phone carton number can therefore differ.

**Count another room** adds to the pending review. Previous edits
and skipped lines stay on it. The existing list editor still supports
other plans and individual edits. Review the initial **Taking it**
choice. The guide has no undecided plan. Approval binds the exact
selected rows and is cleared by editing or skipping. These changes
use the existing grouped copy format. Save a private copy before
closing the tab. A draft that has not been added is temporary.

The two editions share `kit/src/pickwords.mjs`, with 49 common
item names and a carton choice across ten room types. Regenerate
the Swift table with `node kit/make-picks.mjs`. Switching item
languages preserves names already chosen. Exact English and Spanish
catalog pairs in a room can trigger a duplicate review. A match
never edits or merges records. Names outside that vocabulary, two
different rooms or two new entries made on disconnected phones may
still describe the same physical things.

### One temporary photo

The [desktop exercise](../../kit/README.md#count-from-a-picture) stays
inside the count form. An opaque dialog covers the room and takes no
household fields of its own. The file control has no name. Read only
the selected bytes and reset the control immediately. Check type, size,
dimensions and still-image headers before handing a fresh Blob to
`createImageBitmap`. A browser still has to decode the image. Neither
header inspection nor this workflow authenticates a file. Prefer a
downloaded export to a private cloud library on a shared machine.

The [reader](../../kit/src/photofile.mjs) accepts one still PNG or
an ordinary 8-bit JPEG with 32 to 8,192 pixels per side, at most 24 million
pixels and 20 million bytes. It draws a temporary copy with a long edge
up to 1,600 pixels, respecting any orientation applied by the browser.
No data URL, saved image, camera permission, share or network request.
Dispose of late bitmaps, clear the canvas on exit and discard references.
This cannot clear an original, system file history or screen capture.

A [tally](../../kit/src/phototally.mjs) has at most 60 marks. Use the
displayed picture bounds for normalized coordinates. The plus button
requires no coordinates. Display both versions in the same numbered list.
Only the current review can add to the same open room. A changed field,
changed inventory or previous list invalidates it. A draft already
containing 499 chairs can take one more. Adding two leaves the whole
draft untouched. A practice run can never transfer.

#### Test on a computer

1. In a current browser, open the HTML locally while disconnected.
   Follow the drawing with the keyboard and screen reader. Count both
   chairs with **Add one**, remove the first and add it back. Count the
   table and carton. Check the four-piece result, then return to the room.
2. Enter two chairs by hand. Repeat with a downloaded synthetic portrait
   JPEG containing one chair. Check orientation and place a mark at the
   chair. Resize, zoom to 200% and try a nearby second mark. The guide
   should offer **Add one**. Compare the old two plus one with three.
3. On each of three fresh tries, print, hide the tab and open urgent help.
   The private picture and pending counts must leave the screen. Verify
   that the two typed chairs remain and no print preview contains the picture.
4. Confirm a count once. Check normal list review, saving and reopening.
   Inspect a fictional plain export. Only room counts and normal household
   records should remain. Repeat in Spanish and with a PNG. Try an
   unsupported file, cancel the system picker and continue by typing.
   Try a small window, dark mode, the largest text setting and keyboard
   navigation before reporting the browser result.

## What was checked

- `kit/test/photofile.test.mjs`, `kit/test/phototally.test.mjs` and
  `kit/test/photocontrols.test.mjs` exercise the header reader, tally,
  normal approval and bundled script. File selection, image decoding
  and layout are simulated in the last test.
- `kit/test/pickroom.test.mjs` covers all ten sets in both languages,
  catalog drift, private text, repeat taps, table limits, checked edits,
  stale changes, four cartons, 247 loose pieces **plus** four cartons,
  saved-copy reload and partial delivery.
- In Safari’s 320-pixel frame the 237-book exercise used English chair
  and carton names, switched to Spanish for `Libro`, skipped and restored
  the books, returned through urgent help, then saved all six lines.
  Both approvals cleared on skip. Searching `Box 05` found one row.
- In a 375-pixel frame four cartons received a shared description.
  Editing the fourth made only that one fragile. A count of 2.5
  stayed editable. The field exposed the correction to accessibility
  tools, then accepted two. These frames run in desktop Safari.
- `QuickRoomTests` and `QuickRoomStorageTests` cover validation, names,
  independent room IDs, quantities, estimates, decisions, late changes,
  a forced fourth-carton failure, reverse replay and partial receipt.
  The [iPhone rehearsal](../testing/ios-rehearsal.md#count-a-room-by-hand)
  still requires runtime, assistive technology and device checks.
