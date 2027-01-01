# One household, one Apple account

Homer keeps moving records readable locally when the Apple account changes.
The signed-in user can resume sync under the original account. The app has
no automatic reassignment, merging or sign-out erasure.

## First launch and return

1. The entitled build checks the container’s opaque user record name before
   and after finding private zones. A blank identity, failed read or changed
   login gives no answer about how many households exist. A local start
   remains available. The unsigned build uses no production account.
2. With zero zones, the household creation and binding commit in one local
   transaction. With one or more, Homer binds only the selected household.
   An interrupted first download reopens that same selection. A pending
   selection cannot be used to start an unrelated household.
3. **Start fresh on this device** keeps the household on the phone. Opening
   a household from an older offline build without an account record also
   keeps it local. **Review iCloud sync** checks the current account. A
   second explicit action authorizes all moves in the household. Leaving
   the screen, backgrounding, cancellation, an account change or a two-minute
   timeout invalidates an unfinished choice. The local flag is cleared in
   the same transaction that verifies and saves the account.
4. Replacing a local household through the chooser is destructive and
   separate from enabling sync. The app asks for confirmation. The chosen
   zone must still exist under the same account. Its readable summary has
   to match what the person saw. A failed check preserves the local move.
   The transaction checks again for local-only status and records the
   selected replacement before commit. A successful switch removes the
   local household. Keep separate copies of original documents and photos.
5. Migration 28 keeps a device-only cleanup receipt after the database
   transaction commits. Before opening the selected household, Homer
   removes the previous household’s encrypted files, saved predecessors
   and device key. Reopening the app retries this step. A retry cannot
   clear directories that now belong to the replacement household.

No opaque account name goes into the household log, notices or exports.
Account checks are independent of [online analysis](privacy-and-security.md).
Pausing those tools does not disable iCloud or contact Apple to erase data.

## Transfers and callbacks

- A single active pass serializes requests for the same session. Requests
  during a pass can join a following pass. A second device can receive an
  initial batch before the household row exists. A received batch must
  match the selected household. Pending work goes out only after that
  household is present and enabled.
- An account change retires the old engine, discards in-memory queues and
  stops late local writes. When that account returns, a subsequent pass
  can rebuild the engine. Retiring a sync session does not undo work that
  a server already accepted. A pending local action may need an idempotent
  retry. The app also compares the signed-in account at request boundaries
  and uses an independent guard on automatic callbacks. A full sign-out
  or a switch is distinct from an initial sign-in.
- A fetch asks for the selected zone. The receiving path checks the zone
  plus the record name and owning household for events and the file key.
  The batch provider re-reads pending events and verifies encrypted files
  against their original metadata. Deletes have to match the live queue
  for this household. A move’s required marker must be confirmed first.
- Migration 26 discards a previous unscoped engine cursor. Later cursors
  are stored under both the household and the account. A failed local
  batch retires the engine before a later cursor can advance past it.
  Migration 27 adds ownership to event deletions and recovers legacy
  ownership from an unambiguous surviving tombstone. Unresolved entries
  stay queued. See [file recovery](offline-files.md) and
  [move removal](move-removal.md).

Apple documents [account transitions and reset of pending engine state](https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5/event/accountchange),
[account notifications](https://developer.apple.com/documentation/foundation/nsnotification/name-swift.struct/ckaccountchanged),
[zone selection](https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5/fetchchangesoptions/scope-swift.enum/zoneids%28_%3A%29)
and [record providers](https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5/recordzonechangebatch/init%28pendingchanges%3Arecordprovider%3A%29).
See [ADR 0012](decisions/0012-cloudkit-and-service-controls.md) for the limits of encrypted fields and assets.

## Verification and remaining device work

`AccountSelectionTests` uses actual SQLite failures and changing discovery
results. `SyncSessionTests` interrupts in-memory requests after the response
is generated. `SwitchCleanupTests` interrupts both directory removals and key deletion.
`CloudRecordScopeTests` checks Apple SDK identifiers and
account transitions without a live container. The tests include concurrent
writes, a failed local apply, a database upgrade, two- and three-device
convergence and an attempt to reuse an old confirmation.

Use disposable test accounts and a signed development build on dedicated
test devices for the following checks. Never change a personal account
or use household files in this exercise.

1. Create a local test move, cancel linking, restart and verify it stays
   readable without uploads. Switch accounts between the two confirmation
   actions. Verify the old confirmation fails. After a new confirmation,
   inspect the selected private zone for that household only.
2. Restore on another phone. Interrupt before the first household event,
   reopen offline and confirm the name of the action is **Try again**.
   Return online under the original account and finish the restore.
3. Trigger both system and foreground sync. While saving a photo, signing
   out, switching, and returning to the original account should leave
   the local photo readable. Confirm no new records in the other account.
   Repeat for a key, a PDF, file recovery, an edit and a pending deletion.
4. In a throwaway household, confirm the new zone was offered. Change
   accounts or update the remote summary before accepting. Confirm no
   switch, local data loss or launch into a different household. Then
   verify a genuine, explicitly confirmed replacement using synthetic data.
5. Interrupt during encrypted file cleanup. The file system and Keychain
   cannot share a SQLite commit. Verify local cleanup and retry behavior
   on relaunch as a separate release check. A live service, background
   scheduling, operating-system account notifications and actual device
   data protection have not been verified by a local build.
