# 0007. The household record lives in iCloud; the server is a stateless AI gateway

Status: Accepted · Date: 2026-10-08 · Supersedes 0003, 0005 and 0006; amends 0001 and 0004

## Context
With Supabase as the system of record (ADR-0005) we would build and secure accounts, auth, row-level
security, migrations, a job queue, and a central database of where people live, what they own and
when their homes are empty. The app is iOS-only for the foreseeable future (ADR-0001), and iCloud
already gives us identity, storage, sync, offline and sharing. Privacy is the business model, so the
strongest form of the promise is one where we never hold the household record at all.

## Decision
- **The record lives on the device.** Each household's append-only event log and its projections
  are in SQLite on the device (GRDB). Domain logic (reducers, projections, the commit policy, strict
  validation before commit) is Swift in `ios/Packages/`.
- **Sync goes through CloudKit.** `CKSyncEngine` syncs immutable event records into one custom record
  zone per household in the owner's private database (container `iCloud.fm.svetim.homer`). Event
  payloads go in encrypted fields (`encryptedValues`), which Apple can't read. Household members join
  later through a zone-wide `CKShare`.
- **Ordering needs no server.** Each event carries a hybrid logical clock (`hlc`) and a `deviceId`.
  Events are ordered by (`hlc`, `deviceId`, `id`), and reducers are deterministic under that order.
  `recordedAt` is CloudKit's server creation time, an independent timestamp that is also useful as
  evidence.
- **Blobs** (photos, documents) are CKAssets in the household zone. Photos are stored downsampled, and
  blobs are encrypted on device with a per-household key before upload (from Phase 1c).
- **The only server is `services/gateway`, and it is stateless.** It receives exactly what a task
  needs, runs it through `packages/ai`, returns verified output and run metadata, and stores nothing.
  Logs hold metadata only. Requests are authorized with App Attest, and paid tasks with a StoreKit 2
  signed transaction. Internal builds use a development token until external TestFlight.
- **No accounts.** Identity is the user's iCloud account; entitlement is the StoreKit transaction.
- **Class E data** (access codes, live location) stays on the device, in the Keychain or in memory.
  It is never synced or sent anywhere.
- **Deletion** removes the subject's events, projections and records locally and in CloudKit (deletes
  propagate to every device) and appends a content-free tombstone. Deleting a household deletes its
  zone. We hold no copies, so there is nothing to purge on our side.

## Alternatives considered
- **Supabase as system of record (0005)**: full server-side control and easy analytics, but accounts,
  auth, RLS, and a central database of addresses and vacancy windows to build and defend.
- **SwiftData with automatic CloudKit sync**: least code, but opaque sync, no CloudKit sharing for
  household members, no unique constraints, and little control over ordering and encryption.
- **Core Data with `NSPersistentCloudKitContainer`**: supports sharing, but is still opaque for an
  event log and heavier than GRDB plus `CKSyncEngine`.

## Consequences
- Phase 1a gets much smaller: no auth, RLS, migrations or command API.
- `packages/domain`, `services/worker` and `supabase/` are removed. TypeScript remains for the gateway,
  the AI layer, evals and codegen.
- The app writes events, so generated Swift types need strict validation before commit (lenient on
  read, strict on write).
- iCloud quotas apply. Photos are stored downsampled, and the app handles a full iCloud gracefully: it
  keeps data locally and tells the user.
- An Android app would need a different sync transport. The event log (immutable events plus HLC)
  ports to any transport, so this isn't a dead end.
- We can't see usage. The 30/90/180-day Move → House Genie metric needs a small, explicit, anonymous
  telemetry endpoint described in the privacy policy.
- Features that need a mailbox or a link (email forwarding, shared claim packets) use ephemeral,
  end-to-end encrypted relays on the gateway with short TTLs.
