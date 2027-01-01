# 0011. Checking the handoff record offline

Proposed on the Seattle branch, December 27, 2026 UTC. See B130–136 in the
Seattle rehearsal.

## Context

One person records a price change at pickup while a second person scans boxes at
delivery. Both can be offline. A family needs to know which entries it has, whether
those entries still agree with the checks saved at the time, and whether a phone has
the files. Those are three different questions. None establishes liability, authorship,
completeness, a trusted capture time or the physical condition of a piece.

## Decision

Give each household, move and writing device its own sequence. In the transaction
that first persists a native command, derive the move from the command and its live
subject. A box belongs to a move only through a uniquely owned origin in the same
household. Link to the highest surviving position on that device for this move and
household. A retry with the same event ID keeps the original. A failed transaction
leaves no position behind. A missing or unusable predecessor must not prevent the
next observation. Unlinked entries remain visible when they can be scoped.

`EventEnvelope.custodySubject` is the inclusion list for version 1. It covers the
original move document and capture records, box custody checks, offer terms,
company checks, offer scope, requirements, stage, money, condition, journal,
issue, loss value, shipment measurement, tag, booking, booking choice and
reservation events. B251–260 add delivery problem reports and follow-ups to the
version 1 list. B293–323 include each new crew log and its revisions. All three
are new event kinds, with the same canonical encoding and
sequence rules. No already supported event changes its bytes or inclusion.
Older readers that do not understand a report can show a gap. A body, stream
kind, stream identity and household must agree.
Inventory edits, box descriptions, address fields, private home records,
calendar exports, machine proposals, local preferences and task completions
do not belong to this list. A link alone can never claim another move's record.

The optional link lives on the envelope. Migration 23 adds two nullable index
columns to that same row for the next local write. A read reconstructs scope from
the events and projections. A conflicting association makes review unavailable.
Do not re-stamp a restored record, an old envelope, an imported guide or a sync
download. New clients decode a missing link as nil. Old clients can lose new
fields on re-encoding. Upgrade all devices before relying on the new view.

A CloudKit upload places the event, including its link, inside the existing
[encrypted values](https://developer.apple.com/documentation/cloudkit/ckrecord/encryptedvalues).
`occurredAt` comes from the device. When available, `recordedAt` comes from the
[creation date of the cloud record](https://developer.apple.com/documentation/cloudkit/ckrecord/creationdate).
It can be much later. A server acknowledgement fills the missing time without
changing the locally retained payload or link. No additional cloud record, server,
gateway request, location or key is needed.

## Bytes and comparisons

Use [CryptoKit SHA256](https://developer.apple.com/documentation/cryptokit/sha256).
In this section all text is UTF-8, `LF` is one byte 0x0a, and each digest is 64
lowercase hexadecimal digits. The representation for version 1 is the generated
HomerContracts Swift encoding through `HomerJSON.encoder`. Encode the complete
typed envelope with `recordedAt` set to null, sorted keys, no whitespace,
lowercase typed UUIDs, explicit nullable fields, escaped slashes and UTC instants
rounded to three fractional digits. No extra Unicode normalization. There is
no promise that a generic JSON encoder will emit these bytes. The check covers
the decoded fields this reader understands. Changes to fields, formatting or
membership need a version decision and new vectors.

1. A link contains `version = 1`, `moveId`, `position` from 1 to 2,147,483,647,
   `previousSha256` (null precisely at step 1) and `sha256`. Set `sha256` to 64
   ASCII zeros. Hash `homer.custody/1`, LF and the encoded envelope together.
   Store that digest in `sha256`. On review, repeat the operation and check the
   predecessor by device and position. Flag duplicate, missing and different
   predecessors separately. Keep the original sequence even after deletion.
2. To compare a private reference, hash `homer.entry/1`, LF and the encoded
   envelope for each included entry. This time use the actual link, or null
   for an unlinked entry. Sort these hex strings in ascending ASCII order
   and join with LF, with no final LF.
3. Hash `homer.receipt/1`, LF and the joined string together. Display `H1-`
   followed by the result. An empty set has no reference. Compare the full
   value only. A confirmation, display order or time zone change cannot
   affect it. A correction, deletion, new record or later sync can.

The [four-row vector](../../../schemas/vectors/custody.json) was independently
calculated with Python's standard library. For this vector the compact encoding
uses `json.dumps(row, ensure_ascii=False, sort_keys=True, separators=(',', ':'))`
and escapes each slash with a backslash. It includes a non-ASCII label, an
amount, millisecond times, two condition entries and the final reference.

## Alternatives and limits

A single sequence across phones would need to coordinate while offline or rewrite
old checks when two histories merge. A copy of the original events in a second
evidence table would also need its own erasure path. Keep one copy. Tombstones
carry no link. Erasing an entry removes its link and both index values. An
adjacent entry may still hold the earlier digest. An absent tail or entire
writer can be noticed by comparing against a reference kept separately.
An unkeyed digest alone cannot authenticate a writer or protect against someone
replacing a whole history and its reference. Neither partial sync nor gaps are a
fraud diagnosis. Keep originals and independent records.

The reference contains no readable addresses, IDs, money, notes or file data.
It can correlate identical histories, so keep it private. The app rechecks the
live record before copying only the reference on request. It sets
[localOnly](https://developer.apple.com/documentation/uikit/uipasteboard/optionskey/localonly)
and a five-minute [expirationDate](https://developer.apple.com/documentation/uikit/uipasteboard/optionskey/expirationdate).
These options cannot recall a pasted copy. Homer never reads the clipboard to
compare. The previous reference, results and filters clear on dismissal or loss
of the active screen. The rehearsal substitutes a caption and skips clipboard I/O.

The optional file pass reads one bounded regular file at a time with the
existing household key, cipher and associated data. Compare plaintext length
and SHA-256 to the **saved** representation, which can be a resized version.
Recheck membership before and after and flag a file that changed during the
pass. Missing, inaccessible and mismatched copies require different follow-up.
Results are local, transient and dated. They do not request downloads, create a
key, replace a file or certify that a file remains available. Run again after a
download. The reference alone says nothing about which files are on this phone.
