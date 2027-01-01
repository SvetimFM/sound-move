# Correct a carton’s contents

## The mugs aren’t in this one

Taylor has opened the carton with blue tape. The kettle is there.
The six mugs are missing from this carton and also listed on a
green one. Nobody has checked the green carton yet.

1. Use **Find a box or piece** and choose the blue carton. Read the
   labels or tap its QR. See [matching a carton](match-a-carton.md)
   if two have the same number.
2. Open the record and choose **Review this link** for the mugs.
   Check the room, count, description, other possible locations
   and the links that would remain. Similar names get row numbers
   within this list. If the pieces cannot be distinguished, cancel.
3. Check the proposed description and revise or clear it. Verify the
   physical carton and choose **Remove link**. The kettle stays.
   The six mugs remain a single inventory group. Their packing and
   condition checks, valuation, photos and sticker history stay intact.
4. Check the green carton independently. Its existing link is still
   a lead. If that link is also wrong, remove it. **No linked box**
   can now help find the item on the moving list. A missing group at
   delivery still needs its own report.
5. To assign a group elsewhere, open that carton and check the item
   in its contents review. Confirm sealing only when it happened.

A typed description is searchable even without a membership link.
A link can remain when a description is blank. Clearing the words
does not mean the box is empty. Photos remain available separately.

## What is written

`BoxLinkRemoval` starts from the current household, move and stage,
the chosen item and carton IDs, every member of that carton, its
condition, related locations and their checks. Identity is independent
of printed text and screen order. Drafts stay in memory. If a link
or competing record changes before saving, start the review again.
An unavailable member blocks a replacement until the list can be checked.

The proposal can reconstruct a packing-plan description when the whole
original matches. A list beginning with the exact linked labels and
counts can keep a trailing free-text note. Other descriptions pass
through for the resident to check. Any edit resets the confirmation.
New descriptions cannot contain recognized entry credentials. If one
is removed from a legacy record, the new event omits the unsafe prior
value. That edit does not purge existing copies of an older event.

The SQLite writer reads the move again inside the transaction.
One `box.contents_recorded` carries the surviving item IDs, in order.
An optional `box.corrected` updates the description. The writer
checks both results before committing. Erasing an item separately
uses the history of **all** linked cartons to clean old descriptions,
including those already unlinked. A new link correction never deletes
a subject or writes a packing, custody or condition observation.

A whole-box review has additional checks. It pauses for disputed,
held, separately packed, set-aside or unavailable assignments. It
requires a physical match for repeated numbers and disables online
suggestions until those numbers are unique. The resident reviews
omissions before saving. `BoxContentsEdit` carries the reviewed choices
through photo preparation. The write checks the target, stage, room,
membership, quantities, condition and current availability. The
capture event, reviewed label, memberships, optional seal and sync
queue commit in one database transaction. The app separately handles
staged image bytes and cleanup. No photo is required.

## Independent phones

Two people can check different cartons offline. Each correction
belongs to the checked box’s stream. If both remove their respective
links, replay in either order leaves the mugs unassigned. If two people
replace the contents of the **same** carton offline, normal event order
selects a membership list. This is not a merge of their intentions.
Recheck that carton after sync. A correction on one phone cannot reserve
a carton or establish what someone on another phone has actually seen.

## Evidence

`BoxLinkRemovalTests` exercises identity, descriptions, duplicate labels
and refusal to overwrite ambiguous contents. `BoxContentsStorageTests`
uses local SQLite, synthetic capture metadata, reversed replay, an
interrupted transaction and independent stores. The photo tests check
the event references and database state. They cannot establish camera
quality, encryption, durable local image recovery or CloudKit delivery.
Use the [device rehearsal](../testing/ios-rehearsal.md#check-one-contents-link)
for touch, layout, real media and household checks.
