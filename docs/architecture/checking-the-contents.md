# Checking the contents of a carton

A carton can arrive before anyone checks the lamp inside. The truck
has a row for the carton and another for each inventory line. An
intact carton says nothing about the shade. A count of six intact
cups does nothing to the carton’s handoff.

The [unpacking list](unpacking-at-home.md) takes you back to an
unfinished carton from a piece name, label, room or exact mover sticker.

## At an open carton

1. Find the printed number or the item in [the manifest](find-a-box.md).
   Compare the room, box description, label and any mover stickers. Two
   records with the same number require an individual match. An old
   label stays a clue even after a carton is relabeled.
2. At [the truck](working-at-the-truck.md), open **Check contents**. Selections
   always start empty. At delivery check every piece in a chosen line.
   At pickup confirm that the entire line went on the load. Six cups
   and one lamp are two lines and seven pieces.
3. A dent, an incomplete group or a photo belongs to an individual
   line. Save or clear the clean checks first. Review the piece
   separately. A changed record closes the old selection. Reopen the
   box to continue with the remaining lines.
4. Match a disputed link or a suspect sticker before using a shortcut.
   Review estimates, prior counts and losses individually. An external
   or removed reference has no action. A description alone never gives
   Homer permission to create a link or confirm a count.

**I checked all available lines** fills switches for eligible lines.
Saving still requires an explicit action. The preview sums the actual
quantities on those lines. A partial pickup, an earlier delivery
observation including an explicit unchecked status, a held item or a
quantity marked as an estimate cannot turn into a clean receipt here.
A single-item check can document a real correction.

## Record and transaction

The list is derived from the current move. No new event type, permission,
credential, cloud call or copy of an image is needed. The portable guide
tracks pieces and cartons independently without a contents graph.

- `LoadLine.Key` keeps a source type and ID together in the manifest,
  activity labels, truck rows and settled rooms. The item and carton
  can have the same imported ID without sharing delivery evidence.
- `BoxInspection` captures the origin, household, route, selected plan
  and terms, phase history, box, exact membership and other owners of
  each link. It compares the relevant item records, visible room names,
  quantities, custody, observations, claims, sticker history and selected
  photos. Cloud receipt times are normalized only for comparison. They
  remain intact in history. A journal entry or a new unrelated carton
  can arrive during a review.
- The sheet can disable saving early. The SQLite writer has the final
  say. Read the active household and current move again inside the
  transaction. Recreate the inspection. Reject an empty, stale or
  ineligible selection as a whole.
- Generate one existing condition record per selected line, each with a
  distinct part of the command key. Refuse an occupied event or stream,
  including a deleted stream. Append through the usual custody writer.
  Verify each insert and read back the resulting board inside that same
  transaction. Check subject, plan, observation, full quantity and
  outcome for every selected line. A missing last insert rolls back
  all earlier writes. A subsequent display refresh error after a
  successful commit is reported as a saved check.
- The comparison takes one reconciliation per snapshot. Switch changes
  only update local selection. A group save reconstructs the current
  review and the result, with no reconciliation per selected piece.
  The selected carton’s own handoff and custody scans remain unchanged.

## Evidence

The initial six SQLite cases failed on bc6aab8. They covered a server
receipt, a stage round trip, a plan round trip, a replaced sticker,
a repeated command on another box and a final insert ignored by SQLite.
The last two could return success after only part of the requested
group took effect. An independent same-ID check on the earlier build
also showed the lamp and the carton in the room list after either
receipt alone.

- [Domain scenarios](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BoxInspectionTests.swift)
  include two lamps, full and partial groups, changing photos, off-load
  pieces, duplicate numbers, shared IDs and competing memberships.
- [Database scenarios](../../ios/Packages/HomerData/Tests/HomerDataTests/BoxInspectionStoreTests.swift)
  include deletion, replay, an erased household, independent progress,
  a separate damage report and 378 kitchen pieces in three cartons.
- [Rehearsal](../testing/ios-rehearsal.md#inside-a-carton)
  covers the remaining visual, touch and accessibility checks.
