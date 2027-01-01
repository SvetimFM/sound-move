# Check files before leaving home

A quote can be visible because the move record arrived while the original PDF
is missing. A typical example is an estimate you last opened months ago on
another device. A handoff receipt alone says nothing about which files can open
on this device today.

## Resident journey

1. In the schedule, truck, issues or handoff record, choose **Check files for
   offline use**. The check runs locally. It reads one encrypted file at a time
   and can be stopped. When files need attention, the list starts filtered to
   them. Turn off the filter to see the matching files as well.
2. Select a row. For an unavailable file Homer offers only the applicable
   actions. A preserved copy on this device can be checked again. For a PDF,
   choose the exact source through Files. If the household already syncs, a
   separate action can ask the private account for that one copy. A status
   lookup for the current Apple account begins only with that last action.
3. **Open saved copy** reads the file again. Inspect signatures, dates, page
   counts, details and image quality yourself. Keep your own originals.
   Returning to the list refreshes the check after a repair. A missed file
   never prevents reading the typed estimate, logging a request, noting an
   incident or finding public help.

The date is part of the result. A match describes the bytes Homer saved at
ingest, including resized photos and scanned pages. It cannot establish
authorship, completeness, ongoing availability, an independent timestamp or
the presence of a backup. File checks do not mark packing, delivery, payment
or claim tasks complete. They do not alter the [handoff record](decisions/0011-handoff-record.md).

## What the check covers

`OfflineList` uses the same live move projection as the reader. It puts the
selected agreement before other PDFs and the current condition and journal
pictures ahead of the remaining photos and room measurements. Pickup-home
photos recorded without a move are marked as shared. A photo explicitly
belonging to a different move is excluded. Move-specific files at the
destination are included without adding them to the pickup inventory.
A device folder is never treated as the source of move membership.

The check snapshots membership, sizes and file stamps. It re-reads the
projection and stamps after checking the last file. A changed member
invalidates the run. A changed file gets its own warning. No key, account
binding, evidence row, export or blob is created by this action. Apple file
protection or Keychain access may prevent a check while locked. A later
change after any successful read remains possible. Run the check again when
files arrive, the phone locks or the storage situation changes.

## Recovery boundaries

- **This device.** A PDF display failure caused by a bad authentication tag
  or a saved digest mismatch moves the unopened ciphertext aside. A key store
  error leaves it in place. An explicit local search checks only this subject's
  preserved slots. No slot is rotated away. If all three slots hold data and
  another file must be displaced, installation fails closed. A household key
  conflict requires separate resolution.
- **Files.** A picked PDF is opened with security-scoped access and a bounded
  regular-file read. The file provider may use the network. No temporary
  plaintext copy is made by Homer. A renamed file with identical bytes works.
  A new scan, changed annotation or edited file does not. No camera image is
  reconstructed from a different source.
- **iCloud.** The registered sync transport must support this read. The
  selected move and household must be live, the account already bound and
  confirmed, and the blob free of pending deletion or upload. For a received
  attachment without local upload bookkeeping, require the original event's
  server timestamp. Never bind an account, send a change, advance the cursor,
  start document extraction or submit anything to the gateway from recovery.

The transport reads one [CloudKit record](https://developer.apple.com/documentation/cloudkit/ckdatabase/record%28for%3A%29)
from the existing household's private zone. For a photo or scan the record
type is `Blob` and the name is the capture UUID. For a PDF the type is
`DocumentBlob` and the name starts with `doc-` followed by the document UUID.
Check type, zone, owner, exact name and the staged
[CKAsset](https://developer.apple.com/documentation/CloudKit/CKAsset).
Read it while the record and asset are alive. The cap bounds what the app
reads from the staged file. It cannot bound the system's download. A missing
answer never creates a deletion. A cancellation can discard an answer even
if a request already reached Apple.

The app compares the account on both sides of a cloud read and checks the
current session, household, move, subject, tombstones, upload policy, key and
local file again before installation. An account change cannot be made
atomic with the OS or the network. The server can also have a newer change
this device has yet to see. A late result cannot authorize a write after a
locally applied deletion.

Validate the saved plaintext count before allowing its ciphertext size plus
the 28-byte format overhead. Bounded reads refuse final symlinks and use
descriptor stamps. Verify authenticated decryption for the household,
subject and file kind with the existing key, then the exact length and saved
SHA-256. Re-encrypt a matching picked PDF under the same identity. Serialize
the final active-file check and atomic
[protected write](https://developer.apple.com/documentation/foundation/nsdata/writingoptions/completefileprotection)
with other app writers. Preserve displaced ciphertext. Explicit removal
purges active and preserved copies, including when only a preserved copy
remains. Tombstones and pending cleanup cover interrupted removal.

SQLite and the file system cannot form a single atomic transaction. A crash
after preserving the old bytes can leave just that copy. A crash after
installation can leave a stale missing-file flag. Reopen, recheck and use
the preserved-copy option or the original source. Existing queued uploads
can resume on ordinary sync. A previous grant to process an estimate is
unchanged. Pause online tools or remove that grant separately if needed.

## When the local file is waiting to upload

The ordinary queue and the system’s later record request each check the
live household, the pending action and the exact photo, scan or document
against its original event. A capture must still have its room. If the
record belongs to a move, the move must still exist. The check reads only
the canonical protected file, authenticates its contents, compares length
and digest, then rechecks the local row and file stamp. CloudKit receives
an asset URL for the encrypted file. This does not guarantee the operating
system will complete the transfer. Never use the upload indicator as a
backup guarantee.

An absent or damaged copy, an unavailable key and a broken reference leave
the original and pending upload alone. A local warning appears on Move home
and in the privacy settings. An affected move links to its file list. Open
the phone and try again for a temporary lock. For a damaged PDF, an exact
local replacement lets a waiting upload resume under its original policy.
A previously synced file recovered for offline use stays local. Other files
and deletions can proceed. A late failure cannot re-open an accepted upload
or reverse a deletion. The warning includes no names or document contents.

`UploadCheckTests` covers failures before sync and during retries, then
verifies a repaired agreement and its amount on a simulated second device.
On signed test devices also try deleting a waiting item, locking the phone
and changing accounts while a system retry waits. Check CloudKit diagnostics
for the expected encrypted asset and an unrelated completed removal.

## Evidence and device follow-up

`OfflineListTests` exercises shared homes and move boundaries.
`OfflineReportTests` and `OfflineSessionTests` exercise local checks, progress,
changes and reopened previews. `OriginalPDFTests` checks an exact selection,
storage failures and removals. `OriginalCloudKitTests` uses SDK record and
asset objects on local files. `OriginalRecoveryTests` and `OriginalRaceTests`
use isolated SQLite stores, simulated accounts and encrypted files. These
are local tests. See the [UI rehearsal](../testing/ios-rehearsal.md) for the
separate practice app.

**Signed-device procedure still to run.** Use two disposable test phones
with the same test household and test Apple account. Use only synthetic files.
Do not change the Apple account on a personal device.

1. Save one agreement and two photos on A. Confirm upload and read all three
   on B. Save a handoff reference, turn on airplane mode and check all three
   again. Confirm the result is dated and local.
2. With a debug fixture on B only, remove the local copy of the test PDF
   while retaining its row. Check in airplane mode. The missing PDF should
   appear first and the other two files should still open.
3. Reconnect. Request only the PDF. Inspect CloudKit diagnostics for one
   record read in the correct private zone, with no recovery writes and no
   gateway request. Compare the page, byte digest and handoff record to A.
4. Repeat with a photo and room scan. Lock during the request, cancel,
   retire the session and try a separate signed-out run. On a dedicated
   test phone switch to a different test account. Confirm refusal without
   rebinding, then return to the original account.
5. With B offline, delete one subject on A. After B applies the tombstone,
   verify the file, any preserved predecessors and recovery action are gone.
   Repeat with a whole move. Also test disconnected recovery via Files with
   a local-only household, once with an exact PDF and once with an edit.
6. Repeat with VoiceOver, largest text and narrow iPad windows. Confirm
   that an interrupted check never reports full availability, no sheet
   traps focus and typed terms and urgent help remain reachable.
