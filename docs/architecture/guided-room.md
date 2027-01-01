# One room, one decision at a time

Review criteria B790–816 ·
[Guided capture decision](decisions/0009-guided-capture-model-leads.md) ·
[Device rehearsal](../testing/ios-rehearsal.md#guided-room-review)

## A resident’s walk

Lee already has a room list, a measurement and a photo review with
three undecided lines. Lee opens **Walk through this room**. The
camera stays off until Lee selects **Start walkthrough**. Homer explains
where stills go, warns about people, papers and codes, and offers to
include an available measurement and earlier item names. Both choices
start off. Lee can check the exact list or leave before taking a picture.

The screen shows what the online service thinks it sees. Finishing
opens a local review. A suggested coat from a closed closet is an
inference. There is a reason to check, even if the service is confident.
An approximate count, missing photo, unusual size, low confidence or
possible repeat also needs an individual review.

Lee compares two sightings of the same cabinet, keeps the measurement
and edits the count of dishes. A different count invalidates the old
group size. Lee sees which names and whole pictures would be saved.
The photo of the lamp shows the rest of the kitchen, so Lee saves
that line without its photo. Lee closes the review without accepting
the remaining suggestions. The earlier photo batch stays available
under **Earlier reviews**.

## Information boundaries

| Stage | Included | Excluded |
| --- | --- | --- |
| Open | The active move’s origin room, current inventory and available measurements on this device | Camera access, model calls and inventory changes |
| Start | Room kind and the literal label `Room`. Optional item names, categories, counts and status. Optional validated room measurement summary. | Private room name, item IDs, item values, personal notes and precise location |
| Walk | Samples and the bounded context for each `walkthrough_step`, including answers and recent model notes | A video file or audio recording |
| Finish | Referenced JPEGs still available in memory and an editable suggestion list | Inventory events, newly stored photos and model calls during review |
| Confirm | Selected items, provenance, any new [service reports](live-walkthrough.md#when-a-service-report-is-saved), selected photos and their links | Other suggestions, temporary frame identifiers and the model’s room summary |
| Leave | Changes already confirmed, plus preexisting reviews | Unconfirmed live suggestions and newly sampled pictures that no confirmed item uses |

Keeping the whole frame can retain objects the resident skipped and
background details such as a letter on a table. An outline is a location
hint. It does not crop the photo. Omitting a link to a previously saved
photo leaves that photo in the household. Declining to save a picture
cannot retract a sample sent earlier for recognition. Ordinary household
sync is separate from recognition permission.

If the household key has yet to arrive on a second phone, photo
confirmation stops before a database or file write. A key conflict
also stops photo confirmation. The messages distinguish a sync
problem from a damaged picture. The person can retry or review a
single item without saving its photo.

## Local read model

`WalkthroughRoom` checks the active household, move, home and room.
It includes the live item projections, relevant item revisions, survey
captures for this move, and a digest for each local review. A review
showing the same labels after a change and reversal can still be stale.
A change to any of this basis cancels further use of the previous
selection. The UI observes the basis and every write checks it again
in the transaction. A person can close a stale selection and check
Rooms for data that arrived on another device.

The starting list uses short, per-session references. The resident can
exclude all existing names from online work and still get a local
comparison with the inventory. Only undecided measurements from the
current scan can join a new review. A public field filter limits common
mistakes. It cannot identify every private fact someone might enter.
A measurement must pass local file identity and shape checks before use.
When it cannot be read, the resident can continue with that option off.

## What can be confirmed together

`GuidedInventory.reviewLines` compares pending candidates in both
directions with explicit duplicate references, normalized names and
existing room items. An identical name is a reason to compare. It cannot
increase a count by itself. Keep separate lines, keep the target count,
or explicitly add two compatible observed groups up to 500 pieces.
Combining counts marks the result approximate. A measured line wins
over a model suggestion of the same object. For a live comparison, only
the target’s details survive. The save preview shows the resulting line.

The grouped action takes up to 12 eligible lines in order. The
selection includes its revision, the exact candidates and a partition
of previously saved and new samples. Saving reconstructs the expected
choice from the review. Editing, skipping, combining, saving another
selection or changing the room invalidates it. The latest decision
returns a refreshed review, so subsequent choices see the new list.

## One save, including after interruption

1. Check the room snapshot. Prepare metadata-stripped, encrypted
   copies in memory off the UI actor, once per new sample. Keep the
   sample time distinct from the confirmation time.
2. Reserve each fresh file identity and ciphertext digest in
   `guidedFiles`. A reservation contains no photograph, label or upload
   request. Failure before this point needs no file cleanup.
3. Under the database writer, check the basis again. Append capture
   events, upload records, items and observations. Update earlier
   references to a newly decided measurement. Verify resulting items
   and store the confirmed-only local batch. Install the protected files
   exclusively. Delete their reservations in that same transaction.
4. Only a successful commit makes that group available to sync. A
   rollback still has the reservations. Immediate recovery or the next
   launch removes an abandoned file only at its reserved identity, with
   no committed owner and a matching digest. A conflicting file remains
   untouched. Recovery can be retried after a storage interruption.

A filesystem and SQLite have distinct commit mechanisms. A crash can
leave encrypted bytes awaiting cleanup. This protocol keeps a durable
recovery record and prevents a partial group entering household sync.
It cannot protect against physical loss of the device or damage after
a successful commit.

## Earlier records

New batches carry the move identity even without photos. Older batches
can lack it. Opening a batch checks household, home, room and the live
sources and items. Missing or deleted source records exclude the old
batch from the list. A still-existing source whose encrypted file is
unavailable displays a warning. Earlier releases could leave temporary
frame references in a stored walkthrough. Loading clears these references
in memory and marks the evidence missing. Merely reading never rewrites
the old row.

`StoredInventory` keeps photo indices within their own batch. A carried
measurement can have only one decision across these reviews. Source
photo references stay in their original batch. A correction checks
against the current item and previous field value. Later corrections
and removed entries cannot be replaced by a stale review sheet.

## Evidence and limits

Run `GuidedInventoryTests`, `StoredInventoryTests` and `GuidedSaveTests`
alongside the existing inventory, room measurement, scan, deletion,
walkthrough and online-permission suites. The new cases use fictional
homes, real SQLite files and generated JPEGs, including metadata,
damaged inputs, interrupted writes, repeated saves and simultaneous
callers. Device checks remain necessary for camera and permission
behavior, file protection on a locked device, actual CloudKit
propagation, VoiceOver and text layout. Before release, independently
review the sample handling, new file recovery and authorization checks.
