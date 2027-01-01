# 0018. Take a room list to a computer

Proposed on 2026-12-29 for B1819–1852.

## Context

Sam used an iPhone to count six dining chairs and label a box of mugs. Ann
already has offers, dates and a budget in the guide on a laptop. They want
to review the price against the same list. A full import would replace Ann’s
work. Exporting the phone’s journal would expose unrelated household records.
A mover’s crew briefing gives a helper jobs. It has different privacy choices
and can omit belongings that already went on the truck.

## Decision

Use a separate protected list. Both receivers pass it to the existing
[room list review](../room-lists.md). Names can help a resident notice
duplicates. A name or old tag can never select, update or merge a record.

1. **On the phone** open Rooms & inventory → Take a list to a computer. Select a room
   or individual lines. Exact moving groups are selected first. Set-aside
   groups need a separate choice. Inspect the printed names or opt into using
   suitable room and item names. Review the actual output, then protect it
   with a separate password. Choose a destination in Files.
2. **Check the file** against the bytes just prepared. If the file provider
   won’t allow an immediate read, choose the saved file to compare it. A
   matching file can be renamed. A different save of the same lines has
   different bytes. After a successful save, choose **Start another list**
   to review the lines and protect a new file. A canceled picker can retry
   the original file. Confirm the password on the receiving device.
3. **On the computer** open the guide and choose Open a copy. Unlock the
   list. For an existing plan, review the additions against its contents.
   For a new plan, resolve any setup choices first. Review the proposed
   labels, skip or correct lines and confirm any similar names. A closed
   move and the fictional example cannot receive a personal list.
4. **On another phone** use Rooms & inventory → Bring in a list → Open a protected
   list in the intended move. This is a different action from creating a
   move from a whole guide file. Existing typed entries survive a detour.
5. **After approval**, revisit any price comparison based on the former
   inventory. Check the new labels against the actual cartons. In the guide,
   save and check a new whole-move copy. The phone and the computer each
   have their own working record. An edit on one cannot update the other.

## From a scan to the list

A scan is a set of suggestions. After you save a measurement, confirm
the piece in its review. The household can now count it. **Undecided**
means you still need to choose what will move. An undecided chair
counts in the transport estimate but stays out of the computer file.

From **Take a list to a computer**, choose **Review what’s moving** if
offered. The previous selection closes. Use the existing household
checklist to correct a count, review the size and confirm what is going.
Item corrections save separately. Undo is available for the moving
decision on that screen. Check **Left out for review** for other
problems, such as a conflicting box number.

**Back to list** starts a new selection with all names off, all rooms
visible and no lines checked. This also applies if you return without
confirming. Use **Select moving lines only** to choose exact moving
groups and eligible cartons for the current room or all rooms. It clears
set-aside lines for that scope. Other rooms retain their own selections.
Check the preview and decide whether to include any names. This is a new
approval even when you chose the same pieces as before.

The handoff between screens carries only the household and move IDs.
The [export session](../../../ios/Packages/HomerData/Sources/HomerData/PhoneListExport.swift)
checks both IDs and the original inventory before leaving the chooser.
Returning reads the current board and requires the same open move.
The session cannot return from the password or file picker via this
shortcut. A copy already handed to Files remains outside Homer.

## Decision rules

- `PhoneList` reads the original home's rooms, items and cartons in one move.
  No other home, serial number, valuation, note, document, estimate, payment,
  contact field, photo, original record ID, visit date or custody record
  has a file column. Some pieces may be listed with substitute names. A
  resident can omit a whole row or leave the names off. Names can still
  contain private words. The checks cannot recognize them all.
- A loose row has one count from 1 through 500, a plan and a fragile flag.
  A box is one unit with a short reference like *Phone carton 7*. Linked
  groups contribute to its fragile mark and cannot appear again as loose
  pieces. A linked box exports no contents description. Unlinked, eligible
  descriptions are optional. Recopying a carton uses its current number.
  Keep all original stickers.
- Uncertain counts or decisions, missing rooms, repeated identities, box
  conflicts, inconsistent membership, possible overlap between a loose
  name and a box label, and belongings needing a private packing decision
  are held back for separate review. Check this list of omissions before
  relying on a total. Inventory at the starting home can include items the
  resident has already received. Every imported line begins unchecked.
- Similarity looks within one room, including catalog translations and
  names with or without guide labels. A repeated tag, omitted name, alias,
  or changed room can give a false match or hide a real one. Only the
  resident knows if two records refer to the same chair. There is no
  deduplication by inference.
- The phone rechecks ownership and the reviewed inventory before protection,
  after protection and at the save request. As with the crew review,
  ambiguous owners, a retirement in progress and a wipe block access.
  No comparison can prevent a change committed after that final read.
  Once the user gives Files a protected copy, Homer cannot retrieve or
  recall every copy made by other apps or file providers.

## Wire format and lifetime

The [outer contract](../../../schemas/common/SeattleProtectedList.schema.json)
has exactly four keys. Use the same password requirements, fresh 16-byte
salt, 12-byte nonce and platform operations as
[the guide copy](0013-protected-seattle-copies.md). For a list the UTF-8
bytes of `homer.seattle/list/1` are the fixed format and authenticated
label. The move label retains its original meaning. See
[Apple AES.GCM](https://developer.apple.com/documentation/cryptokit/aes/gcm)
and [Web Crypto additional data](https://developer.mozilla.org/en-US/docs/Web/API/AesGcmParams).
The Apple writer uses [system randomness](https://developer.apple.com/documentation/security/secrandomcopybytes%28_%3A_%3A_%3A%29),
CommonCrypto and CryptoKit. The guide uses Web Crypto. There is no
plain-list download or automatic fallback on this route.

Limit a protected list to 176 KiB, including JSON overhead. Reject an unknown
version, extra or repeated key, bad type or noncanonical binary encoding.
After authentication, the only allowed content is a UTF-8 table of up to
128 KiB and 300 data rows. The exact header is
`Room,Item,Quantity,Type,Plan,Fragile`. Use LF after every row, including the
last one. Room and item are NFC, trimmed, double-quoted strings. Double every
interior quote. Write an unpadded count, a type (`item` or `box`), a plan
(`move`, `donate`, `discard`, `sell` or `storage`) and `yes` or `no`.
Compare the full decoded table to the canonical rendering of the checked rows.
The existing manual CSV and pasted note choices keep their broader grammar.

There is no server, key escrow, activity event, plaintext temporary file,
clipboard operation, or export preference. A private preview still exposes
the displayed contents. System services such as password managers, screenshots
and file storage operate independently. Clearing memory is best effort.
Canceling a job invalidates its result. Work in a system library may finish.
A match confirms only which bytes were read. Opening a file cannot prove
authorship, recency, completeness, identity or that a mover handled an item.

## Verification

Use [the phone rehearsal](../../testing/ios-rehearsal.md#take-a-list-to-a-computer)
with fictional records. The Apple test created
[one protected list](../../../schemas/vectors/phone-list-apple.json). The
shipped inline script received it and made
[a protected whole move](../../../schemas/vectors/phone-list-book.json).
The return check imports the saved move with fresh identifiers into SQLite.
The [independent example](../../../schemas/fixtures/SeattleProtectedList/known.json)
uses [these four lines](../../../schemas/vectors/phone-list.csv). Its test
generator has fixed, public practice inputs. Never use a practice password
with real records.

The following commands exercise a new file on every run from the repository
root on macOS. Use a new temporary directory. Only these test targets read the
exchange variables. Keep the synthetic output separate from real moves.

```sh
folder="$(mktemp -d)" || exit 1
node scripts/protected-list-fixture.mjs | cmp - schemas/fixtures/SeattleProtectedList/known.json
swift test --package-path ios/Packages/HomerDomain --filter 'PhoneList|RoomList|QuickRoom'
HOMER_TEST_LIST_DIRECTORY="$folder" swift test --package-path ios/Packages/HomerData --filter PhoneListStorageTests
HOMER_TEST_LIST_DIRECTORY="$folder" node --test --test-concurrency=1 kit/test/phone-list.test.mjs kit/test/bundle.test.mjs
HOMER_TEST_LIST_DIRECTORY="$folder" node --test --test-concurrency=1 kit/test/delivery-journey.test.mjs
HOMER_TEST_LIST_RETURN="$folder/practice-guide.json" HOMER_TEST_DELIVERY_RETURN="$folder/practice-delivery.json" \
  swift test --package-path ios/Packages/HomerData --filter 'roundTripFromTheShippedGuide|deliveryRecordFromTheShippedGuide'
```

Package tests, synthetic file exchange and a test double for browser controls
leave real Files behavior, accessibility, device storage and the required
independent security review as separate release checks.

## Bring back a later delivery record

The second save is a different question from importing an inventory.
A resident may have followed up on a missing delivery from another
computer. Their earlier list is still useful. A later correction
needs to survive even if the original account no longer belongs in
a request. Confirm the destination and the dates before using the
file. An import makes another move. It never merges two moves for you.

The [test of the shipped guide](../../../kit/test/delivery-journey.test.mjs)
opens the first saved move in a fresh page. It records one $149.22
payment and two separate requests for $2,400 at the same time. The
earlier request is resolved. Eleven delivery reports make 13 issues.
The first two start with the same heading. One is resolved. On the
other, a correction precedes nine later calls and a final requested
amount of zero. There are still eight pieces to check. The next
protected download is verified and reopened. The old copy stays intact.

The [database check](../../../ios/Packages/HomerData/Tests/HomerDataTests/DeliveryReturnTests.swift)
previews the complete record. It checks the event count before
acceptance, gives the records new local IDs, reopens the database,
compares times and relationships, and reviews the corrected report.
One new office call makes the earlier edit stale. Only a new review
can close it. None of these actions checks off a piece or records
another payment.

The [fixed example](../../../schemas/vectors/phone-delivery-book.json)
is a second protected save of the same fictional household, using the
existing **public practice password**. It is for repeatable tests.
The [handoff script](../../../scripts/check-handoffs.py) starts with
a new protected phone list. It checks both saves on the normal path
and repeats the exchange with the browser’s `randomUUID` method
absent. The [test adapter](../../../kit/test/guide-runtime.mjs)
keeps the platform’s own random bytes and password protection. Each
route must create records before saving. The second pair of test
files has `-bytes` in the names. In this rehearsal the Apple tests
report a SHA-256 checksum of each protected input they opened. The
script requires exactly one match for each role. An older test
binary or a test that only opens the repository examples cannot
satisfy this check. The checksums are for comparing fictional test
inputs. They cannot authenticate a file from someone else.

To try the same checks by hand,
repeat the final Swift command above with `practice-guide-bytes.json`
and `practice-delivery-bytes.json`.

Both methods use test data only. Rehearse a real save,
duplicate-file prompts, a canceled import and deletion in Files
on the devices you intend to support.
