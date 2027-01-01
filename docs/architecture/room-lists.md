# Start with an existing inventory

A hand-typed note, copied cells and a text file all lead to the same review in
**Belongings → Bring in a list**. On iOS, **Use my own list** makes it the first
suggested action for a new move. A particular room also offers an entry point
with its name already filled in. A due pickup or unresolved demand still gets
priority. No camera, address or service is required to create this list.

For a room without a prepared list, [count it by hand](count-a-room.md).
The same catalog supplies a small set of English and Spanish equivalents
for the similar-name check on a prepared list.

When the original list is on an iPhone, [take a protected list](decisions/0018-taking-a-list.md).
It uses the same review. “Phone carton” is a reference to an earlier label.
A similar name with or without the printed prefix can lead to a duplicate
warning. Check the actual piece and room before deciding whether to keep it.

## Two ways to start

With a note, try the following example.

```text
Dining:
6 × Chair
Table
[Bedroom]
55 inch TV
2x4 shelf
```

Write a count with × or put a space **after** a typed x. A dimension,
model number, bullet or checkbox has a different meaning. Checkboxes in a note do not become custody records. Set a
default room for lines before a heading. Choose Plain list if the first item
has a comma. In a table, a blank room uses the default, never the previous row.
Put column names in the first nonempty row. Copy this example into the review.

```csv
Habitación,Artículo,Cantidad,Tipo,Destino,Frágil
Comedor,Silla,6,objeto,llevar,no
Pasillo,Lámpara,1,objeto,llevar,sí
Pasillo,Lámpara,1,objeto,llevar,no
Cuarto,Cama,1,objeto,donar,no
Cocina,"Platos, tazas",1,caja,llevar,sí
```

Expect four rooms, eight loose pieces, one carton and one piece staying behind.
The two lamps are separate lines. Skip one and restore it. Confirm both checks,
then change a fragile flag. Confirm again. At pickup all nine units still need a
check. In iOS the count separates eight pieces from one box. The guide uses a
single number series across both types. Its first box here is Box 05. A direct
iOS list assigns the next free **box** number. When importing a guide, iOS keeps
Box 05 and the earlier loose-piece tags so existing paperwork still works.

## Check a number at the start of a name

Try pasting this note. It deliberately mixes a bare number, dimensions
and a marked quantity.

```text
Entry:
2 Xbox controllers
8 × 10 rug
3x Lamps
```

The review lists five loose pieces. The first two names start with
numbers. Keep the rug as one. Choose **Edit** for the controllers, change
the name to **Xbox controllers** and the quantity to **2**. Confirm
the new total of six. Reopen the saved list. Expect two controllers,
one rug and three lamps.

* Use `2×Xbox controllers`, `2x Xbox controllers` or a quantity column
  to specify a count. An x followed immediately by letters can be part
  of a word, size or product name. Keep even `3xChair` together until
  the person clarifies it. This is a change for compact typed counts.
* If the text following the marker also starts with a digit, the whole
  string can be a measurement. To record two identical rugs use
  `Item,Quantity` with the row `8 × 10 rug,2`. Copying an estimate
  into this screen could also confuse a row number with a count.
  [Review the offer separately](compare-inventory.md).
* The [same rules](../../kit/src/lists.mjs) apply to the browser
  and native room list, including a space after a typed x. An attached
  x cannot suppress the credential check on the following word. Only
  the visible review can change a count. The warning is a reminder.
  Previously saved records remain as they were. Recheck older entries
  if a name, size or total looks wrong.

## Type from a picture

The guide keeps the [photo reference](../../kit/README.md#type-beside-a-photo)
in a disclosure alongside the existing list. `PaperControls` can focus the
textarea and never takes ownership of its value. The file and slider have no
form names. They do not start a review or stop a text import. Loading a
replacement discards the old picture once the chooser returns a file.
Canceling the chooser leaves the view in place if the tab stayed visible.

The same `PhotoFile.Reader` used for counting furniture checks bytes and
image bounds before a local decode and compares the result with the header.
The browser may apply orientation. A single downscaled, white-backed canvas
stays off the page. `PaperWindow.frame` computes a quarter-turn transform and
a clipping window from that original each time, preserving both edge rows.
The preview has no export or object URL. Removing it zeroes both canvas
dimensions and cancels the read token. Review receives the same typed
values as it would if the disclosure had stayed shut. Closing or navigating
away follows the ordinary editor’s discard rules. Browser file history,
operating system screenshots and the original file remain outside Homer.

For the hands-on check, use only a fabricated photo of the following
inventory, turned sideways. Put the first and last quantities close to
the ends of the page.

```text
Kitchen:
2 × Chair
Hall:
4 × Lamp
```

1. Open the current local guide offline on a laptop, then on a phone in
   a browser that can run local scripts. Check English and Spanish photo
   controls, dark mode, large text and a keyboard. Try reading the label and
   percentage with a screen reader. Note browsers that expose only a preview.
2. Start with the first two lines typed. Open the picture, turn it upright
   and check both ends at triple width. Tab into the picture and scroll
   sideways. Use **Type below** and finish the two remaining lines. Check
   the cursor and any selected text. Cancel a replacement, then try a bad
   image and an oversized file. Never allow a stale preview under an error.
3. Open it again. Print, hide the tab and fold the section on separate runs.
   Verify the typed list survives each operation and the image is absent
   from print preview. If the mobile picker hides the page, verify the
   original stays private and typing remains available.
4. Duplicate the last line. Check the warning, correct it and confirm two
   rooms and six pieces after review. Save a private copy, reopen it and
   confirm the counts. No photo or filename should follow the entries.
   Check separately that navigating away clears the editor.

## Input contract

| Input | Handling |
| --- | --- |
| Size | UTF-8 TXT, CSV or TSV, maximum 131,072 bytes and 300 item rows per review. Up to 2,048 UTF-16 units per physical line. Export a spreadsheet to text first. No workbook, hidden sheet, merged cells or multiline fields |
| Separators | Tabs for copied spreadsheet cells, commas or semicolons for CSV. Quote a field containing the separator and double interior quotes |
| Headers | Item or Artículo is required in a table. Room, Quantity, Type, Plan and Fragile are optional and can be reordered. English and Spanish words can be combined. Remove unrecognized or repeated columns |
| Count | One through 500. Blank means one. Use either a leading count or a Quantity cell. Split pieces that need different plans, individual evidence or conditions |
| Cartons | Type Box or Caja, count one and plan Move. A description does not identify individual items, create a packing event or mark anything loaded. A loose tool box stays a loose piece |
| Other defaults | Blank Type uses the selected default, initially loose. Blank Plan means Move and blank Fragile stays off. A different plan keeps the entry but excludes it from this truck |
| Privacy | Short names only. Remove contacts, street addresses, access details, notes, links and formulas. Checks catch common patterns and controls. They cannot recognize every private detail. Source errors identify the line without echoing the rejected text |

## Decision and storage boundary

1. Both clients parse locally. Native uses `SharedQueue.CheckedFile` on a scoped
   picker URL with a regular descriptor, a size bound and a second file stamp.
   The browser checks a bounded slice and decodes with strict UTF-8. Late results
   from replaced files and closed forms cannot replace the next source.
2. `RoomListReview` and `Roster.summarize` compare names in the same room after
   trimming, normalization, spacing and case handling. A name collision across
   existing rooms requires a distinct name. A similar piece requires a separate
   approval. The list never decides which two objects are physically the same.
3. The review shows physical line numbers, counts and assignments. The guide
   displays 20 lines per page, with a similar-names filter. Corrections and
   exclusions recalculate the totals. Editing the original text starts a new
   review. A sync refresh keeps the current edits but clears approval.
4. The browser builds a validated copy of the current book. Saving a private
   copy is explicit. The resident can [protect the download](decisions/0013-protected-seattle-copies.md).
   A quantity greater than one uses the existing `homer.seattle/3` groups,
   also retained in v4 through v6. Native reads the selected file through the
   independent-move review.
5. `HouseholdStore.saveRoomList` rechecks the household, move, origin, rooms,
   items, cartons and phase within the same write that appends the reviewed
   events. A new room, item with disposition, or carton gets a fresh ID. The
   source reference stores the user action and original line number. The file,
   its name, raw table, errors and skipped lines are absent from the events.
   Like other approved inventory, these events can sync with the household.
6. Native volume and weight are estimates for the **whole** group using the
   name-based `packed_size_v1` rule at 0.3 confidence. If one estimate is too
   large for its contract, that axis is unmeasured. A missing range blocks a
   complete total, fit verdict or quote-volume ratio. Review it in Belongings.
   The browser requires explicit sizes. Neither path creates a price.

## Check copied text before counting

In the browser only, the [copied line check](../../kit/src/copied.mjs)
sits between the editor and the normal list review. A user pastes text
or types it. No clipboard read, image selection, recognition request or
external service is part of this step. A separate
[practice exercise](../../kit/README.md#check-text-copied-from-a-photo)
explains Apple’s optional text selection and its limits.

The helper handles one column of up to 12 short lines of loose pieces.
It can offer the name next to a leading number. Every quantity starts
blank. The source line stays visible with its original line number,
including gaps. A second number, price, unsupported column, contact
pattern or common carton label can stop the check. Point back to the
affected line without putting its text into the error. Filters cannot
identify every sensitive word, combined line or transcription error.

1. Keep edits on the current sheet. Back returns to the pasted list,
   after confirmation when the reviewer has typed. Moving to a new
   sheet clears any temporary photo in the reference panel.
2. Require an explicit choice for each line. Recheck edited names, room
   and whole counts. Rebuild an ordinary note from kept choices only.
   A skipped entry never becomes a one-piece default.
3. Apply the existing [roster review](../../kit/src/roster.mjs) to the
   new note. Its source editor now has the checked text. It never needs
   the previous page, guessed numbers or omitted lines. Keep repeated
   names subject to the ordinary second confirmation.
4. Bind the check to the live move object and its inventory and setup
   snapshot before the final copy-on-write update. Ignore delayed events
   from the earlier form. The stored inventory format is unchanged.
   The browser receives no authority to modify a mover’s offer.

## Reproduce

Run `node --test kit/test/{copied,lists,roster}.test.mjs`. The table in
[room-lists.json](../../schemas/vectors/room-lists.json) is also decoded in
`RoomListTests`. Regenerate the shared vocabulary with `node kit/make-lists.mjs`.
The browser's reviewed [Spanish guide copy](../../schemas/vectors/seattle-rooms.json)
comes from `kit/test/room-copy.mjs`. `RoomListFileTests` imports that copy and
checks its group, lamp tags, flagged carton, storage and donation in SQLite.
`RoomListStorageTests` covers reversed replay, an aborted last write and the
247-piece case. Independently, the browser counts 247 loose pieces plus 21
cartons across 12 pages, then receives four of six chairs. The [native rehearsal](../testing/ios-rehearsal.md)
includes the cancellation path, relaunch and duplicate re-import.
