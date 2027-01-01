# Find the kettle on the first night

Kai knows the kettle was in the kitchen. The carton says **Box 02**.
The mover’s sticker says **B-002**. The room in the new home is called
**Café counter**. Each is useful at a different point in the move.

## At delivery or at home

On iPhone choose **Unpack and check** at the truck or in **Home
record**. The first rows are received cartons with unchecked linked
pieces. Try **Kettle**, **kitchen kettle**, **Box 2** or **Caja #002**.
Switch to **Find a mover sticker** for the exact code with its zeros.
If the search finds a completed line, choose **Show all matching lines**.
Keep the paper, QR label and room handy to distinguish duplicates.

An item shows its explicit carton assignments and the delivery state
of each carton. A description alone cannot establish what’s inside.
When the carton is confirmed, choose **Check contents** and select the
intact lines you checked in person. Review a partial line or problem
individually. Review a loose line directly. Scanning the carton does
not receive the kettle. A second box claiming the same kettle requires
review and cannot inflate either carton’s outstanding count.

In **Your rooms** a confirmed kettle can be found by either room after
a change. A pending hit leads back to the corresponding check. Private
models, makers and serials stay in confirmed room search. An earlier
placement, receipt, note, photo and service history never become
delivery search terms. A correction can remove an item from the room
list, pause its reminders and keep a path to erase its earlier private
records. See [home changes and reminders](after-delivery.md).

## With a printed list

In the offline guide open **Belongings** during delivery or at home.
Search before recording even the first receipt. Use the actual printed
tag for a box or loose line. **Still checking** and **In your rooms**
have separate results and page controls. A damaged piece is among
those received. A missing piece and one still unchecked are separate.
A set of six chairs with four here, one damaged, one missing and one
unchecked has **one** left to check. The set stays out of rooms.
Reopening a report and correcting it requires an explicit review.
Save a new protected copy after changing a count.

The guide carries independent carton and item lines. It cannot infer a
contents list from an imported description. On iPhone an explicitly
moving carton becomes a box with its printed number, description
and recorded handoffs. A loose line keeps its guide tag in the name.
Neither record invents membership or evidence of a physical QR scan.

## Implementation

- [Shared examples](../../schemas/vectors/box-search.json) cover printed
  numbers, item and box prefixes, room words, word order, accent handling,
  scripts and invalid input. Both clients keep household and sticker
  lookup separate. A generic number can match several labels. An
  ambiguous sticker cannot choose a line. A typed search never writes an
  observation or persists in a booking, export or sync record.
- [The directory](../../ios/Packages/HomerDomain/Sources/HomerDomain/HomeRoomIndex.swift)
  and [unpacking queue](../../ios/Packages/HomerDomain/Sources/HomerDomain/UnpackingIndex.swift)
  share one reconciliation in Home. They keep separate search fields.
  A carton and an item each have a typed key, even when IDs coincide
  in an import. That distinction also applies to pickup membership
  and observation history. Quantities are counts of pieces or boxes.
  Search totals count lines.
- Board changes rebuild the observed index. The SwiftUI search state lives
  in a child view. Edits call the existing [contents inspection](checking-the-contents.md)
  and condition writers after refreshing. The latter checks the
  relevant route, stage sequence, plan, item, outcome, room, associated
  carton records, sticker assignments and competing tags again at save.
  An unrelated journal entry or an upload receipt by itself does not
  supersede a review. The [guide](../../kit/src/home.mjs) uses a separate
  presentation session with a bounded result list. Both paths retain
  the search while the resident checks the next piece.

## Verification · B1321–1356

Before the changes, the iPhone room projection missed 22 of the 48
shared examples. Five mutations to the carton records were accepted
during an item review. In the guide a search for Box 7 could find 70
and 700 and miss 07. The first arrival lacked a room search. Earlier
status and correction paths could bypass review.

| Scenario | Repeatable evidence |
| --- | --- |
| Original and new rooms, assignment changes, exact labels | [BoxFinderTests](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BoxFinderTests.swift) |
| Similar names, a donation with the carton’s ID, unavailable links, held pieces, estimates, two boxes numbered 6, similar lamps across rooms and a return to pickup | [BoxInspectionTests](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BoxInspectionTests.swift) |
| Record erasure access, a hidden room, conflicting device stickers, duplicate and reversed replay | [UnpackingStoreTests](../../ios/Packages/HomerData/Tests/HomerDataTests/UnpackingStoreTests.swift) |
| Moving carton, loose table, set-aside stool and a renamed room after a guide import and reversed replay | [SeattleGuideTests](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleGuideTests.swift) |
| 247 pieces, 21 cartons, 226 lines, three reports and 201 individual archive searches | [SeattleLargeMoveTests](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleLargeMoveTests.swift) |
| Empty, long, private and hostile searches, first arrival, changed loss, preserved counts, stage, version and room after reopening | [Guide tests](../../kit/test/unpacking.test.mjs) |

In Safari at 320 by 600 CSS pixels a fictional import required 17
additional keyboard steps to get back to the search. After the fix
focus returned to it directly. The exercise included an exact **Caja
#007** match, the partial chair count, a rejected unconfirmed change,
paging and a return to urgent help. These are local functional checks.
[Native UI rehearsal](../testing/ios-rehearsal.md#find-a-piece-after-delivery),
assistive technology and live two-device sync still need a device run.
