# Erasing one move

In **Your moves**, open the move to check first. Choose **Review move for erasure**.
The same short reference appears on the list and in the review. Check both addresses
by city, pickup date, stage, contents, documents and open issues. Cancel leaves the
move unchanged. Save any evidence needed for a claim before erasing. This action
doesn't contact anyone, cancel a service or withdraw a payment.

## Where the boundary falls

One household can contain several moves. Each move Homer creates owns two new home
IDs. Two Seattle addresses with the same spelling can still be separate homes. A
new inventory created with **Move again** owns its own items. A reference to an
earlier copy establishes provenance only. A legacy pair of moves that actually
shares a home ID cannot use whole-move erasure.

| Records | Ownership |
| --- | --- |
| Move and prior versions | Move stream ID |
| Addresses, sizes and rooms | Home IDs on specific events in the household stream |
| Inventory, acquired items, boxes, photos and scans | Creation record names an owned home. Any explicit move ID must agree. |
| Documents | `document.received` names the move |
| Bids, lead checks, bookings, ledger, disputes, conditions, stickers, maintenance, drafts, claims and other entries | Their own typed move ID |
| Suggestions, permissions, upload work and reminders | Local home, room, document or move association, checked in the same transaction |

The household and its key, unrelated moves, independently copied belongings, unassigned
inbox files, original mail, downloads, shared copies, paper and calendar exports survive.
Erasure updates the live record. It cannot promise forensic removal from storage pages,
backups, an in-flight network request, a recipient's device or a household that never
syncs. Users must update their devices before relying on a new event type.

## Review and commit

1. `HouseholdStore.reviewMoveRemoval` reads the active household, the current board
   and a snapshot of everything in scope. The snapshot includes event IDs and hashes
   of local suggestions. Even a change with identical counts requires a new review.
   A server confirmation alone doesn't change the scope.
2. Review is read-only. A separate acknowledgement and destructive confirmation
   are required. The write repeats all ownership checks and recomputes the snapshot.
   Any mismatch or failure aborts the SQLite transaction. The user can retry from
   a new review.
3. `MoveCleanup` inserts a `move.erased` marker containing the move and both home
   identifiers. It removes just the relevant household events and their projections,
   all versions and local work. Individual subject streams also get stable,
   content-free `subject.deleted` markers. They retain IDs, time and provenance.
   The database records work owed to the filesystem and cloud before committing.
4. A successful local change dismisses that move and its navigation. The last move
   returns to setup within the same household. Notification planning recomputes from
   surviving preferences. File cleanup can retry without a network, even if the
   app stopped immediately after the database commit. A file error after commit
   is reported separately from database failure.

## Sync and interruption

- The deletion is independent of clock order. A move marker blocks later direct
  changes. A member marker rejects later revisions even if the creation event is
  gone. An offline phone may create a previously unknown subject. When its creation
  record arrives, Homer checks its ownership, makes the missing member marker and
  removes any orphan edits that arrived before the creation record.
- The two local indexes in migration 22 contain identifiers only. Old deleted
  photos with observation links lose those links too. Edits about a surviving
  photo continue to work. The normal household wipe clears both indexes.
- A delayed CloudKit save resolves the event ID against the live store in the
  bound household. Files need a live subject, an upload row and no tombstone.
  Deleted event payloads are not held in the retry queue. Account checks still
  apply. When an event deletion is queued the transport withdraws any waiting save.
- Work to remove a move's records from the cloud waits for the corresponding
  marker's server timestamp. Cloud event deletion is requested in groups of at
  most 100. Only confirmations from that group clear its rows. A transient error
  or a missing acknowledgement leaves work pending. File removal also needs local
  cleanup and cloud confirmation. Other devices learn the change on successful sync.
  A local confirmation does not mean every device or backup has been updated.

## Verification

See `MoveErasureTests` and `MoveRemovalTests` in the domain and data packages.
They exercise a real disk database, abort on the final write, upgrade an older
database and replay disconnected replicas using the in-memory transport. The
[rehearsal scheme](../testing/ios-rehearsal.md) includes the cancellation,
second-move and last-move paths. A separate signed two-device test with synthetic
data is needed for actual CloudKit delivery and operating-system notifications.
Do not test removal in a personal household.
