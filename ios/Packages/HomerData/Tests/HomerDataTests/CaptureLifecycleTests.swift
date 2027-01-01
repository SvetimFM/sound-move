import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

private let validSHA256 = String(repeating: "ab", count: 32)

// --- room/capture append and projection -----------------------------------------------------

@Test func appendAndProjectARoom() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let homeId = UUID()
    let envelopes = try Commands.addRoom(
        householdId: householdId, homeId: homeId, name: "Kitchen", kind: .kitchen,
        context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)),
    )
    try store.append(envelopes)

    let rooms = try store.rooms(homeId: homeId)
    #expect(rooms.count == 1)
    #expect(rooms[0].name == "Kitchen")
    #expect(rooms[0].kind == .kitchen)
}

@Test func appendAndProjectACapture() throws {
    let store = try HouseholdStore()
    let roomId = UUID()
    let envelopes = try Commands.addCapture(
        householdId: UUID(), homeId: UUID(), roomId: roomId, moveId: nil,
        mediaType: .heic, widthPx: 100, heightPx: 100, byteCount: 500, sha256: validSHA256,
        takenAt: Date(), custodyPoint: .survey, source: .camera,
        context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)),
    )
    try store.append(envelopes)
    guard case .captureAdded(let payload) = envelopes[0].event else {
        Issue.record("expected captureAdded")
        return
    }

    let captures = try store.captures(roomId: roomId)
    #expect(captures.count == 1)
    #expect(captures[0].id == payload.captureId)
    #expect(try store.allCaptures().count == 1)
}

// RoomPlan 1 (docs/briefs/roomplan-1-capture-per-room.md): a roomplan_summary capture has no
// pixels, so widthPx/heightPx round-trip as nil through the migrated (v11), nullable columns -
// never a fabricated 0x0 - and its JSON-encoded content stores and decrypts through
// `CaptureBlobStore` exactly like a photo's bytes would, since that store never knew it was
// handling an image in the first place.
@Test func appendAndProjectARoomPlanSummaryCaptureWithNilDimensions() throws {
    let store = try HouseholdStore()
    let roomId = UUID()
    let envelopes = try Commands.addCapture(
        householdId: UUID(), homeId: UUID(), roomId: roomId, moveId: nil,
        mediaType: .roomplanSummary, widthPx: nil, heightPx: nil, byteCount: 1842, sha256: validSHA256,
        takenAt: Date(), custodyPoint: .survey, source: .roomplanScan,
        context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)),
    )
    try store.append(envelopes)

    let captures = try store.captures(roomId: roomId)
    #expect(captures.count == 1)
    #expect(captures[0].mediaType == .roomplanSummary)
    #expect(captures[0].widthPx == nil)
    #expect(captures[0].heightPx == nil)
    #expect(captures[0].source == .roomplanScan)
}

/// `CaptureBlobStore.processAndSaveRoomPlanSummary` - the same encode/hash/encrypt/save pipeline
/// shape as `processAndSave` (photos), proven end to end: what it reports back matches what
/// decrypting the saved blob and re-hashing it independently finds.
@Test func processAndSaveRoomPlanSummaryEncodesHashesEncryptsAndSavesTheSummary() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let blobStore = try makeTestBlobStore(keyStore: keyStore)
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let captureId = UUID()

    let summary = RoomPlanSummary(
        dimensions: RoomPlanDimensions(widthFt: 12, lengthFt: 10, wallHeightFt: 8),
        surfaces: [RoomPlanSurface(kind: .window, widthFt: 3, heightFt: 4)],
        objects: [RoomPlanObject(category: .sofa, widthFt: 7, lengthFt: 3, heightFt: 2.8, confidence: .high)],
    )

    let processed = try blobStore.processAndSaveRoomPlanSummary(summary, householdId: householdId, captureId: captureId)

    // `JSONEncoder` (Foundation on Darwin) does not guarantee the same key order across two
    // separate `encode()` calls for an equal value, even with no concurrency involved - so this
    // checks the actual stored bytes against themselves (byteCount/sha256 re-derived from what
    // was actually decrypted) and the *decoded* value for equality, never two independently
    // re-encoded byte strings against each other.
    let decrypted = try blobStore.decryptedImageData(householdId: householdId, captureId: captureId)
    let storedPlaintext = try #require(decrypted)
    #expect(processed.byteCount == storedPlaintext.count)
    let expectedSHA256 = SHA256.hash(data: storedPlaintext).map { String(format: "%02x", $0) }.joined()
    #expect(processed.sha256 == expectedSHA256)
    #expect(try JSONDecoder().decode(RoomPlanSummary.self, from: storedPlaintext) == summary)
}

// --- deletion: physical, everywhere, tombstoned ------------------------------------------------

/// Builds a household with one capture (event appended, blob encrypted and saved locally,
/// upload queued) on a fresh store/syncer pair sharing `cloud`. Returns everything a test needs
/// to then delete it and check the aftermath.
private func makeHouseholdWithOneCapture(cloud: InMemoryCloud) throws -> (
    store: HouseholdStore, syncer: HouseholdSyncer, keyStore: any HouseholdKeyStoring,
    blobStore: CaptureBlobStore, householdId: UUID, roomId: UUID, captureId: UUID,
    hlcGen: HLCGenerator, deviceId: UUID,
) {
    let keyStore = InMemoryHouseholdKeyStore()
    let store = try HouseholdStore()
    let blobStore = try makeTestBlobStore(keyStore: keyStore)
    let syncer = HouseholdSyncer(
        store: store, transport: InMemorySyncTransport(cloud: cloud), keyStore: keyStore, blobStore: blobStore, documentBlobStore: try makeTestDocumentBlobStore(),
    )

    let hlcGen = HLCGenerator()
    let deviceId = UUID()
    func ctx() -> CommandContext { CommandContext(deviceId: deviceId, hlc: hlcGen.now()) }

    let householdEnvelopes = try Commands.createHousehold(context: ctx())
    try store.append(householdEnvelopes)
    let householdId = householdEnvelopes[0].householdId
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)

    let home = UUID()
    let room = try Commands.addRoom(householdId: householdId, homeId: home, name: "Study", kind: .other, context: ctx())
    try store.append(room)
    let roomId = try #require(try store.rooms(homeId: home).first).id
    let captureEnvelopes = try Commands.addCapture(
        householdId: householdId, homeId: home, roomId: roomId, moveId: nil,
        mediaType: .jpeg, widthPx: 10, heightPx: 10, byteCount: 11, sha256: DocumentBlobStore.sha256Hex(Data("photo bytes".utf8)),
        takenAt: Date(), custodyPoint: .survey, source: .camera, context: ctx(),
    )
    try store.append(captureEnvelopes)
    guard case .captureAdded(let payload) = captureEnvelopes[0].event else {
        struct Unexpected: Error {}
        throw Unexpected()
    }
    let captureId = payload.captureId

    try blobStore.encryptAndSave(plaintext: Data("photo bytes".utf8), householdId: householdId, captureId: captureId)
    try store.insertPendingBlobUpload(captureId: captureId, householdId: householdId, byteCount: 11)

    return (store, syncer, keyStore, blobStore, householdId, roomId, captureId, hlcGen, deviceId)
}

@Test func deletingACaptureRemovesEventsRowAndFileThenWritesTheTombstone() async throws {
    let cloud = InMemoryCloud()
    let (store, syncer, _, blobStore, householdId, roomId, captureId, hlcGen, deviceId) =
        try makeHouseholdWithOneCapture(cloud: cloud)

    try await syncer.syncOnce()  // uploads the key, the capture.added event and the blob
    #expect(try store.captures(roomId: roomId).count == 1)

    try syncer.deleteCapture(
        householdId: householdId, captureId: captureId,
        context: CommandContext(deviceId: deviceId, hlc: hlcGen.now()),
    )

    // Locally: the original `capture.added` event is gone (only the deletion pair remains), the
    // projection row is gone, and the local blob file is gone.
    let remainingEvents = try store.envelopes(streamId: captureId).map(\.event)
    #expect(remainingEvents.count == 2)
    guard case .captureDeleted = remainingEvents[0] else {
        Issue.record("expected captureDeleted first, got \(remainingEvents[0])")
        return
    }
    guard case .subjectDeleted(let tombstone) = remainingEvents[1] else {
        Issue.record("expected subjectDeleted second, got \(remainingEvents[1])")
        return
    }
    #expect(tombstone.subjectType == .capture)
    #expect(tombstone.subjectId == captureId)
    #expect(try store.captures(roomId: roomId).isEmpty)
    #expect(!blobStore.hasLocalFile(captureId: captureId))
}

@Test func deletingACapturePropagatesToTheCloudRecordAndToOtherDevices() async throws {
    let cloud = InMemoryCloud()
    let (_, syncer, _, _, householdId, roomId, captureId, hlcGen, deviceId) =
        try makeHouseholdWithOneCapture(cloud: cloud)

    try await syncer.syncOnce()

    // A second device catches up *before* the deletion, so it genuinely has the capture - and
    // its blob file, locally.
    let observerStore = try HouseholdStore()
    let observerBlobStore = try makeTestBlobStore()
    let observerSyncer = HouseholdSyncer(
        store: observerStore, transport: InMemorySyncTransport(cloud: cloud),
        keyStore: InMemoryHouseholdKeyStore(), blobStore: observerBlobStore, documentBlobStore: try makeTestDocumentBlobStore(),
    )
    try await observerSyncer.syncOnce()
    #expect(try observerStore.captures(roomId: roomId).count == 1)
    #expect(observerBlobStore.hasLocalFile(captureId: captureId))

    try syncer.deleteCapture(
        householdId: householdId, captureId: captureId,
        context: CommandContext(deviceId: deviceId, hlc: hlcGen.now()),
    )
    try await syncer.syncOnce()  // propagates the event deletion and the blob deletion

    #expect(try await InMemorySyncTransport(cloud: cloud).downloadBlob(captureId: captureId) == nil)

    // Fix round 1 item 5 (security H1/M2/M4): the observer device re-syncs, learns of the
    // deletion it didn't initiate, and must purge its *local ciphertext file* too, not just the
    // event/projection rows - `HouseholdStore.append`'s side effects alone never touched the
    // file; `HouseholdSyncer.syncOnce` has to as well.
    try await observerSyncer.syncOnce()
    #expect(!observerBlobStore.hasLocalFile(captureId: captureId))

    // A brand new (third) device, syncing from scratch, never sees `capture.added` at all - only
    // the tombstone pair - proving the cloud's own `Event` record for it is really gone, not
    // just locally hidden.
    let freshStore = try HouseholdStore()
    let freshSyncer = HouseholdSyncer(
        store: freshStore, transport: InMemorySyncTransport(cloud: cloud),
        keyStore: InMemoryHouseholdKeyStore(), blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )
    try await freshSyncer.syncOnce()
    let freshEvents = try freshStore.envelopes(streamId: captureId).map(\.event)
    #expect(freshEvents.count == 2)
    for event in freshEvents {
        if case .captureAdded = event { Issue.record("capture.added should have been physically deleted") }
    }
    #expect(try freshStore.captures(roomId: roomId).isEmpty)
}

// --- blob and key sync between two simulated devices --------------------------------------

@Test func secondDeviceReceivesTheBlobBeforeTheKeyThenDecryptsOnceItArrives() async throws {
    let cloud = InMemoryCloud()
    let (storeA, _, keyStoreA, blobStoreA, householdId, roomId, captureId, hlcGen, deviceA) =
        try makeHouseholdWithOneCapture(cloud: cloud)
    let transportA = InMemorySyncTransport(cloud: cloud)

    // Device A uploads the event and the blob directly - but deliberately not the key yet - so
    // device B can be shown receiving the blob before the key exists in the cloud at all.
    let confirmed = try await transportA.upload(try storeA.pendingEnvelopes())
    try storeA.append(confirmed)
    let outcome = try await transportA.queueBlobUpload(
        BlobUpload(captureId: captureId, householdId: householdId, fileURL: blobStoreA.fileURL(captureId: captureId))
    )
    #expect(outcome == .uploaded)

    let keyStoreB = InMemoryHouseholdKeyStore()
    let storeB = try HouseholdStore()
    let blobStoreB = try makeTestBlobStore(keyStore: keyStoreB)
    let syncerB = HouseholdSyncer(
        store: storeB, transport: InMemorySyncTransport(cloud: cloud), keyStore: keyStoreB, blobStore: blobStoreB, documentBlobStore: try makeTestDocumentBlobStore(),
    )
    try await syncerB.syncOnce()

    #expect(try storeB.captures(roomId: roomId).count == 1)  // the event arrived
    #expect(blobStoreB.hasLocalFile(captureId: captureId))  // ... and so did the blob
    #expect(try keyStoreB.loadKey(householdId: householdId) == nil)  // ... but not the key yet
    #expect(throws: CaptureBlobStore.Error.householdKeyUnavailable) {
        try blobStoreB.decryptedImageData(householdId: householdId, captureId: captureId)
    }

    // Device A uploads its key (a normal sync pass), and device B syncs again.
    let syncerA = HouseholdSyncer(store: storeA, transport: transportA, keyStore: keyStoreA, blobStore: blobStoreA, documentBlobStore: try makeTestDocumentBlobStore())
    try await syncerA.syncOnce()
    try await syncerB.syncOnce()

    let decrypted = try blobStoreB.decryptedImageData(householdId: householdId, captureId: captureId)
    #expect(decrypted == Data("photo bytes".utf8))
    _ = (hlcGen, deviceA)  // only needed to keep makeHouseholdWithOneCapture's signature uniform
}

@Test func twoDevicesConvergeOnARoomAndItsCaptureAfterSyncing() async throws {
    let cloud = InMemoryCloud()
    let (storeA, syncerA, _, _, _, roomId, captureId, _, _) = try makeHouseholdWithOneCapture(cloud: cloud)

    let keyStoreB = InMemoryHouseholdKeyStore()
    let storeB = try HouseholdStore()
    let blobStoreB = try makeTestBlobStore(keyStore: keyStoreB)
    let syncerB = HouseholdSyncer(
        store: storeB, transport: InMemorySyncTransport(cloud: cloud), keyStore: keyStoreB, blobStore: blobStoreB, documentBlobStore: try makeTestDocumentBlobStore(),
    )

    try await syncerA.syncOnce()
    try await syncerB.syncOnce()

    let capturesA = try storeA.captures(roomId: roomId).map(\.id)
    let capturesB = try storeB.captures(roomId: roomId).map(\.id)
    #expect(capturesA == capturesB)
    #expect(blobStoreB.hasLocalFile(captureId: captureId))
    let householdIdB = try storeB.household()!.id
    let decrypted = try blobStoreB.decryptedImageData(householdId: householdIdB, captureId: captureId)
    #expect(decrypted == Data("photo bytes".utf8))
}

// --- quota exceeded ---------------------------------------------------------------------------

@Test func quotaExceededKeepsTheBlobLocalAndSurfacesStatusThenRetriesSuccessfully() async throws {
    let cloud = InMemoryCloud()
    cloud.setQuotaRemainingBytes(5)  // smaller than the blob about to be uploaded
    let (_, syncer, _, blobStore, _, _, captureId, _, _) = try makeHouseholdWithOneCapture(cloud: cloud)

    try await syncer.syncOnce()

    #expect(await syncer.status == .quotaExceeded)
    #expect(blobStore.hasLocalFile(captureId: captureId))  // kept locally, not lost
    #expect(try await InMemorySyncTransport(cloud: cloud).downloadBlob(captureId: captureId) == nil)

    // Space frees up; the same pending upload is retried like any other, with no special action
    // needed from the caller.
    cloud.setQuotaRemainingBytes(nil)
    try await syncer.syncOnce()

    #expect(await syncer.status != .quotaExceeded)
    #expect(try await InMemorySyncTransport(cloud: cloud).downloadBlob(captureId: captureId) != nil)
}

// --- missing local file (Fix round 1 item 4) -----------------------------------------------

/// A `pendingUpload` blob whose local file is gone (the app was killed mid-encrypt, storage was
/// cleared, or similar) must not make `uploadPendingBlobs` loop over it silently forever - it
/// gets a distinct, UI-visible `missingFile` flag instead, every pass, until the file is there.
@Test func pendingUploadWithNoLocalFileIsFlaggedMissingRatherThanLoopedOverSilently() async throws {
    let cloud = InMemoryCloud()
    let keyStore = InMemoryHouseholdKeyStore()
    let store = try HouseholdStore()
    let blobStore = try makeTestBlobStore(keyStore: keyStore)
    let syncer = HouseholdSyncer(store: store, transport: InMemorySyncTransport(cloud: cloud), keyStore: keyStore, blobStore: blobStore, documentBlobStore: try makeTestDocumentBlobStore())

    let home = try SeattleTestMove(store)
    let householdId = home.householdID
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let bytes = Data("recovered".utf8)
    let captureId = try home.capture(bytes, point: .survey)
    // Only the live receipt and pending row, no encrypted file yet.
    try store.insertPendingBlobUpload(captureId: captureId, householdId: householdId, byteCount: bytes.count)
    #expect(try !store.isBlobMissingFile(captureId: captureId))

    try await syncer.syncOnce()

    #expect(try store.isBlobMissingFile(captureId: captureId))
    #expect(try await InMemorySyncTransport(cloud: cloud).downloadBlob(captureId: captureId) == nil)  // never uploaded

    // The file shows up later (for example a retried encrypt); the very next pass uploads it
    // normally and clears the flag, with no special recovery action needed.
    try blobStore.encryptAndSave(plaintext: Data("recovered".utf8), householdId: householdId, captureId: captureId)
    try await syncer.syncOnce()

    #expect(try !store.isBlobMissingFile(captureId: captureId))
    #expect(try await InMemorySyncTransport(cloud: cloud).downloadBlob(captureId: captureId) != nil)
}

// --- delete-while-uploading (Fix round 1 item 6, security) ---------------------------------

/// A blob row must never move from `pendingDeletion` back to `uploaded` - a save confirmation
/// for an upload that was already in flight when the capture was deleted must not resurrect it,
/// or nothing would ever queue the remote delete that keeps it from persisting in iCloud.
@Test func lateUploadConfirmationNeverResurrectsAPendingDeletionBlob() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let captureId = UUID()
    try store.insertPendingBlobUpload(captureId: captureId, householdId: householdId, byteCount: 10)

    // The capture is deleted while that upload is still in flight.
    let deletion = try Commands.deleteCapture(
        householdId: householdId, captureId: captureId,
        context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)),
    )
    try store.append(deletion)
    #expect(try store.pendingBlobDeletions() == [captureId])

    // The in-flight upload's confirmation lands after the deletion already won locally.
    try store.markBlobUploaded(captureId: captureId)

    #expect(try store.pendingBlobDeletions() == [captureId])  // still queued for a remote delete
}

/// End-to-end version of the same race: the blob really is saved remotely (via a direct upload
/// racing ahead of the capture's deletion), the confirmation lands after the delete, and a sync
/// pass still has to remove it from the cloud - "saved" must never win over "deleted".
@Test func uploadConfirmationAfterDeletionStillRequestsARemoteDelete() async throws {
    let cloud = InMemoryCloud()
    let keyStore = InMemoryHouseholdKeyStore()
    let store = try HouseholdStore()
    let blobStore = try makeTestBlobStore(keyStore: keyStore)
    let syncer = HouseholdSyncer(store: store, transport: InMemorySyncTransport(cloud: cloud), keyStore: keyStore, blobStore: blobStore, documentBlobStore: try makeTestDocumentBlobStore())

    let householdEnvelopes = try Commands.createHousehold(context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)))
    try store.append(householdEnvelopes)
    let householdId = householdEnvelopes[0].householdId
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)

    let captureId = UUID()
    try blobStore.encryptAndSave(plaintext: Data("racing".utf8), householdId: householdId, captureId: captureId)
    try store.insertPendingBlobUpload(captureId: captureId, householdId: householdId, byteCount: 1)

    let outcome = try await InMemorySyncTransport(cloud: cloud).queueBlobUpload(
        BlobUpload(captureId: captureId, householdId: householdId, fileURL: blobStore.fileURL(captureId: captureId))
    )
    #expect(outcome == .uploaded)  // the blob is genuinely sitting in the cloud now

    try syncer.deleteCapture(
        householdId: householdId, captureId: captureId,
        context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 2, counter: 0)),
    )
    try store.markBlobUploaded(captureId: captureId)  // the race: this "succeeds" after the delete

    try await syncer.syncOnce()

    #expect(try await InMemorySyncTransport(cloud: cloud).downloadBlob(captureId: captureId) == nil)
}

// --- tombstone-aware append (Fix round 1 item 7) --------------------------------------------

/// A hand-built `capture.added` envelope with a *given* captureId/streamId and hlc - unlike
/// `Commands.addCapture`, which always derives its own captureId, these tests need one that
/// matches a separately-built deletion pair's stream exactly.
private func captureAddedEnvelope(householdId: UUID, captureId: UUID, roomId: UUID, hlc: String) -> EventEnvelope {
    EventEnvelope(
        id: UUID(), householdId: householdId, streamType: .capture, streamId: captureId,
        hlc: hlc, deviceId: UUID(),
        event: .captureAdded(
            CaptureAdded(
                type: "capture.added", captureId: captureId, homeId: UUID(), roomId: roomId, moveId: nil,
                mediaType: .jpeg, widthPx: 10, heightPx: 10, byteCount: 1, sha256: String(repeating: "ab", count: 32),
                takenAt: Date(), custodyPoint: .survey, source: .camera,
            )
        ),
        schemaVersion: 1, actor: Actor(kind: .user, id: nil, displayName: nil),
        provenance: [
            Provenance(
                source: SourceRef(kind: .userInput, id: "x", locator: nil),
                extractor: Extractor(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil,
            )
        ],
        proposalId: nil, causationId: UUID(), correlationId: UUID(), occurredAt: Date(), recordedAt: nil,
    )
}

/// A `capture.added` that arrives (or is replayed) after its own tombstone is already known must
/// never be inserted - a fetch batch is not guaranteed to be hlc-ordered, so this can happen
/// regardless of which device authored which event. Runs both tombstone orders: `capture.deleted`
/// then `subject.deleted` (the common case), and `subject.deleted` arriving *first* (correctness
/// item 6's scenario - a fetch batch can legally deliver it before `capture.deleted` even though
/// its hlc always sorts after it).
@Test func lateCaptureAddedIsNeverInsertedOnceEitherTombstoneIsKnown() throws {
    for reverseTombstoneOrder in [false, true] {
        let store = try HouseholdStore()
        let householdId = UUID()
        let roomId = UUID()
        let captureId = UUID()

        let added = captureAddedEnvelope(householdId: householdId, captureId: captureId, roomId: roomId, hlc: "000000001000000:00000")
        let deletion = try Commands.deleteCapture(
            householdId: householdId, captureId: captureId,
            context: CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator(clock: HLCPhysicalClock { 1_900_000_000_000 })),
        )
        #expect(deletion.count == 2)
        let captureDeleted = deletion[0]
        let subjectDeleted = deletion[1]

        // Apply both tombstone events first (in the order under test), then the late `added`.
        let tombstonesInOrder = reverseTombstoneOrder ? [subjectDeleted, captureDeleted] : [captureDeleted, subjectDeleted]
        try store.append(tombstonesInOrder)
        try store.append([added])

        #expect(try store.captures(roomId: roomId).isEmpty)
        let events = try store.envelopes(streamId: captureId)
        #expect(events.count == 2)  // only the tombstone pair - `added` was never inserted
        for event in events {
            if case .captureAdded = event.event { Issue.record("capture.added must never be inserted once a tombstone is known") }
        }
    }
}

// --- Fix round 2 item 1 (M3): a stuck or over-quota record never blocks another, or a deletion ---

/// Before this fix, `CloudKitSyncTransport.availability` folded a stuck non-transient failure
/// into the same signal `syncOnce` gates a *whole pass* on - meaning one bad record anywhere
/// could stop every other record, deletions included, from ever reaching the cloud.
/// `InMemorySyncTransport` never had an `availability` bug of its own to reproduce (it was
/// always `.available`), but it also had no way to simulate a stuck record at all before Fix
/// round 2 item 0 - this proves the behavior the fix guarantees end to end, through the one
/// transport-agnostic path (`HouseholdSyncer`) both transports share.
private func queueAnotherPicture(_ text: String, store: HouseholdStore, blobStore: CaptureBlobStore,
                                 owner: UUID, existing: UUID) throws -> UUID {
    let source = try #require(try store.capture(id: existing))
    let data = Data(text.utf8)
    let record = try Commands.addCapture(householdId: owner, homeId: source.homeId, roomId: source.roomId,
        moveId: nil, mediaType: .jpeg, widthPx: 4, heightPx: 4, byteCount: data.count,
        sha256: DocumentBlobStore.sha256Hex(data), takenAt: Date(), custodyPoint: .survey, source: .camera,
        context: CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator()))[0]
    try blobStore.encryptAndSave(plaintext: data, householdId: owner, captureId: record.streamId)
    try store.appendLocalMedia(record)
    return record.streamId
}

@Test func aStuckBlobNeverBlocksALaterDeletionFromReachingTheCloud() async throws {
    let cloud = InMemoryCloud()
    let (store, syncer, _, blobStore, householdId, _, captureId, hlcGen, deviceId) =
        try makeHouseholdWithOneCapture(cloud: cloud)

    // A second capture whose blob is stuck forever (a non-transient failure, not quota).
    let stuckCaptureId = try queueAnotherPicture("stuck", store: store, blobStore: blobStore,
        owner: householdId, existing: captureId)
    cloud.simulateRecordFailure(id: stuckCaptureId, .nonTransient)

    try await syncer.syncOnce()  // uploads the key, the first capture's event and blob - the stuck one stays stuck.
    #expect(try store.pendingBlobUploads().map(\.captureId).contains(stuckCaptureId))  // still pending, not lost
    #expect(await syncer.status == .error)  // surfaced for the UI...

    try syncer.deleteCapture(
        householdId: householdId, captureId: captureId,
        context: CommandContext(deviceId: deviceId, hlc: hlcGen.now()),
    )
    try await syncer.syncOnce()  // ...but never gates this pass: the deletion must still go through.

    #expect(try await InMemorySyncTransport(cloud: cloud).downloadBlob(captureId: captureId) == nil)
    #expect(try store.pendingBlobDeletions().isEmpty)
}

/// Same guarantee, for quota specifically - Fix round 1 already proved quota doesn't wedge the
/// *same* capture's own retry; this proves it doesn't block a *different* record either, now that
/// `syncOnce` no longer gates on any per-record signal at all.
@Test func quotaExceededOnOneBlobNeverBlocksAnotherCapturesDeletion() async throws {
    let cloud = InMemoryCloud()
    let (store, syncer, _, blobStore, householdId, _, captureId, hlcGen, deviceId) = try makeHouseholdWithOneCapture(cloud: cloud)

    let overQuotaCaptureId = try queueAnotherPicture("too big", store: store, blobStore: blobStore,
        owner: householdId, existing: captureId)
    cloud.simulateRecordFailure(id: overQuotaCaptureId, .quotaExceeded)

    try await syncer.syncOnce()
    #expect(await syncer.status == .quotaExceeded)
    #expect(try store.pendingBlobUploads().map(\.captureId).contains(overQuotaCaptureId))  // still pending, not lost

    try syncer.deleteCapture(
        householdId: householdId, captureId: captureId,
        context: CommandContext(deviceId: deviceId, hlc: hlcGen.now()),
    )
    try await syncer.syncOnce()

    #expect(try store.pendingBlobDeletions().isEmpty)
    #expect(try await InMemorySyncTransport(cloud: cloud).downloadBlob(captureId: captureId) == nil)
}

// --- Fix round 2 item 2 (M2 residual): deletion confirmed, not assumed -------------------------

/// "The call didn't throw" was never the same thing as "CloudKit confirmed the record is gone" -
/// before this fix, `HouseholdSyncer` cleared its local `pendingDeletion` row the moment
/// `queueBlobDeletion` returned, whether or not anything was actually confirmed.
@Test func pendingDeletionBlobRowStaysQueuedUntilTheTransportConfirmsTheDelete() async throws {
    let cloud = InMemoryCloud()
    let (store, syncer, _, _, householdId, _, captureId, hlcGen, deviceId) = try makeHouseholdWithOneCapture(cloud: cloud)
    try await syncer.syncOnce()

    cloud.simulateDeletionNeverConfirms(id: captureId)
    try syncer.deleteCapture(
        householdId: householdId, captureId: captureId,
        context: CommandContext(deviceId: deviceId, hlc: hlcGen.now()),
    )
    try await syncer.syncOnce()

    #expect(try store.pendingBlobDeletions() == [captureId])  // still queued - never assumed done
    #expect(try await InMemorySyncTransport(cloud: cloud).downloadBlob(captureId: captureId) != nil)  // genuinely still there

    // Once the transport actually confirms it (including after a pass where it didn't)...
    cloud.simulateDeletionNeverConfirms(id: captureId, false)
    try await syncer.syncOnce()

    #expect(try store.pendingBlobDeletions().isEmpty)
    #expect(try await InMemorySyncTransport(cloud: cloud).downloadBlob(captureId: captureId) == nil)
}

/// Same guarantee for event deletions (`PendingEventDeletionRow`, not `BlobRow`).
@Test func pendingEventDeletionStaysQueuedUntilTheTransportConfirmsTheDelete() async throws {
    let cloud = InMemoryCloud()
    let (store, syncer, _, _, householdId, _, captureId, hlcGen, deviceId) = try makeHouseholdWithOneCapture(cloud: cloud)
    try await syncer.syncOnce()

    try syncer.deleteCapture(
        householdId: householdId, captureId: captureId,
        context: CommandContext(deviceId: deviceId, hlc: hlcGen.now()),
    )
    let queued = try store.pendingEventDeletions()
    #expect(queued.count == 1)
    let eventId = queued[0].eventId
    cloud.simulateDeletionNeverConfirms(id: eventId)

    try await syncer.syncOnce()
    #expect(try store.pendingEventDeletions().map(\.eventId) == [eventId])

    cloud.simulateDeletionNeverConfirms(id: eventId, false)
    try await syncer.syncOnce()
    #expect(try store.pendingEventDeletions().isEmpty)
}

// --- Fix round 2 item 3 (the download race) and item 4 (out-of-order blob) --------------------

/// `consumeBlobCiphertext` (what both transports funnel a downloaded blob through) writes the
/// file *then* re-checks liveness - closing the race where a tombstone lands between "ask" and
/// "write". A capture that was already tombstoned by the time its blob is consumed must never
/// keep the ciphertext around.
@Test func blobDownloadedAfterItsCaptureIsAlreadyTombstonedIsPurgedRatherThanKept() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let store = try HouseholdStore()
    let blobStore = try makeTestBlobStore(keyStore: keyStore)
    let syncer = HouseholdSyncer(
        store: store, transport: InMemorySyncTransport(cloud: InMemoryCloud()), keyStore: keyStore, blobStore: blobStore, documentBlobStore: try makeTestDocumentBlobStore(),
    )

    let householdId = UUID()
    let captureId = UUID()
    let deletion = try Commands.deleteCapture(
        householdId: householdId, captureId: captureId,
        context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)),
    )
    try store.append(deletion)  // tombstoned (or never added at all outside this tombstone) before its blob's download ever lands.

    try syncer.consumeBlobCiphertext(captureId: captureId, ciphertext: Data("too late".utf8))

    #expect(!blobStore.hasLocalFile(captureId: captureId))
}

/// A `Blob` record arriving before its `capture.added` is kept as an orphan ciphertext with no
/// plaintext yet, then "attaches" the moment the event arrives - nothing more has to happen for
/// `decryptedImageData` to find and decrypt it, since it never cared *when* the file appeared.
@Test func blobArrivingBeforeItsCaptureAddedIsKeptAsAnOrphanThenAttachedWhenTheEventArrives() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let store = try HouseholdStore()
    let blobStore = try makeTestBlobStore(keyStore: keyStore)
    let syncer = HouseholdSyncer(
        store: store, transport: InMemorySyncTransport(cloud: InMemoryCloud()), keyStore: keyStore, blobStore: blobStore, documentBlobStore: try makeTestDocumentBlobStore(),
    )

    let householdId = UUID()
    let key = SymmetricKey(size: .bits256)
    try keyStore.store(key, householdId: householdId)
    let roomId = UUID()
    let captureId = UUID()
    let ciphertext = try BlobCipher.seal(plaintext: Data("orphan".utf8), key: key, kind: .capture, householdId: householdId, recordId: captureId)

    try syncer.consumeBlobCiphertext(captureId: captureId, ciphertext: ciphertext)
    #expect(blobStore.hasLocalFile(captureId: captureId))  // kept, not dropped
    #expect(try store.captures(roomId: roomId).isEmpty)  // genuinely not added yet - not mistaken for live

    let added = captureAddedEnvelope(householdId: householdId, captureId: captureId, roomId: roomId, hlc: "000000001000000:00000")
    try store.append([added])

    #expect(try store.captures(roomId: roomId).count == 1)
    #expect(try blobStore.decryptedImageData(householdId: householdId, captureId: captureId) == Data("orphan".utf8))
}

/// The other half of item 4: an orphan blob waiting for its event must be purged, not kept
/// forever, if a deletion arrives instead of the `capture.added` it was waiting for.
@Test func orphanBlobIsPurgedIfADeletionArrivesInsteadOfItsCaptureAdded() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let store = try HouseholdStore()
    let blobStore = try makeTestBlobStore(keyStore: keyStore)
    let syncer = HouseholdSyncer(
        store: store, transport: InMemorySyncTransport(cloud: InMemoryCloud()), keyStore: keyStore, blobStore: blobStore, documentBlobStore: try makeTestDocumentBlobStore(),
    )

    let householdId = UUID()
    let captureId = UUID()
    try syncer.consumeBlobCiphertext(captureId: captureId, ciphertext: Data("orphan".utf8))
    #expect(blobStore.hasLocalFile(captureId: captureId))

    let deletion = try Commands.deleteCapture(
        householdId: householdId, captureId: captureId,
        context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)),
    )
    try store.append(deletion)

    // A later re-delivery of the same blob (a retried or re-ordered fetch could do this) must
    // purge it now that the tombstone is known, not resurrect or re-keep it.
    try syncer.consumeBlobCiphertext(captureId: captureId, ciphertext: Data("orphan".utf8))
    #expect(!blobStore.hasLocalFile(captureId: captureId))
}

// --- Fix round 2 item 5 (L5): a household key mismatch is detected, even once this device ------
// --- already has a key of its own --------------------------------------------------------------

/// Before this fix, a device that already had a local key only ever *uploaded* it in
/// `syncHouseholdKey` and never looked at the remote value again - so a genuine divergence after
/// that point was never detected. Now it always also pulls and compares.
@Test func syncHouseholdKeyDetectsADivergenceEvenWhenThisDeviceAlreadyHasAKey() async throws {
    let cloud = InMemoryCloud()
    let (_, syncer, keyStore, _, householdId, _, _, _, _) = try makeHouseholdWithOneCapture(cloud: cloud)
    try await syncer.syncOnce()  // uploads this device's key; the cloud now holds exactly that value.

    // Simulate the remote key having diverged - never supposed to happen for a genuine
    // household, but exactly what a real conflict (or a bug) looks like from this device's side.
    let divergentKeyData = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    cloud.setHouseholdKeyForTesting(householdId: householdId, keyData: divergentKeyData)

    do {
        try await syncer.syncOnce()
        Issue.record("expected HouseholdKeyConflict")
    } catch let error as HouseholdKeyConflict {
        #expect(error == HouseholdKeyConflict(householdId: householdId))
    } catch {
        Issue.record("expected HouseholdKeyConflict, got \(error)")
    }

    // The conflict stays sticky, blocking `loadKey` (and so capture/decryption) too.
    #expect(throws: HouseholdKeyConflict(householdId: householdId)) {
        try keyStore.loadKey(householdId: householdId)
    }
}

// --- Fix round 2 item 7 ("Apple ID switch") ----------------------------------------------------

/// Binds the household to whichever account first syncs it; once signed into a *different*
/// account, nothing uploads - no event, and (structurally, since this gate runs before any of
/// them) no blob, no key, no zone either - until the original account is signed back in.
@Test func switchingToADifferentAccountStopsSyncingUntilSignedBackIntoTheOriginalOne() async throws {
    let cloud = InMemoryCloud()
    let (store, _, keyStore, blobStore, householdId, roomId, _, hlcGen, deviceId) = try makeHouseholdWithOneCapture(cloud: cloud)
    let transport = InMemorySyncTransport(cloud: cloud)
    let syncer = HouseholdSyncer(store: store, transport: transport, keyStore: keyStore, blobStore: blobStore, documentBlobStore: try makeTestDocumentBlobStore())

    try await syncer.syncOnce()  // binds to the fake's default account and uploads everything pending so far.
    #expect(try store.pendingEnvelopes().isEmpty)

    let secondCapture = try Commands.addCapture(
        householdId: householdId, homeId: UUID(), roomId: roomId, moveId: nil,
        mediaType: .jpeg, widthPx: 1, heightPx: 1, byteCount: 1, sha256: String(repeating: "cd", count: 32),
        takenAt: Date(), custodyPoint: .survey, source: .camera,
        context: CommandContext(deviceId: deviceId, hlc: hlcGen.now()),
    )
    try store.append(secondCapture)

    transport.simulateSignedInAccount("a-different-apple-id")
    try await syncer.syncOnce()

    // Still pending - this pass must not have touched the network at all once mismatched.
    #expect(try store.pendingEnvelopes().map(\.id) == [secondCapture[0].id])

    transport.simulateSignedInAccount(InMemorySyncTransport.defaultAccountID)
    try await syncer.syncOnce()

    #expect(try store.pendingEnvelopes().isEmpty)
}

/// The projection must clear as soon as *either* tombstone event is folded - not only
/// `capture.deleted` - so `subject.deleted` arriving first still hides the capture immediately,
/// rather than waiting for `capture.deleted` to show up too.
@Test func projectionClearsAsSoonAsEitherTombstoneIsFoldedRegardlessOfOrder() throws {
    for reverseOrder in [false, true] {
        let store = try HouseholdStore()
        let householdId = UUID()
        let roomId = UUID()
        let captureId = UUID()

        let added = captureAddedEnvelope(householdId: householdId, captureId: captureId, roomId: roomId, hlc: "000000001000000:00000")
        try store.append([added])
        #expect(try store.captures(roomId: roomId).count == 1)

        let deletion = try Commands.deleteCapture(
            householdId: householdId, captureId: captureId,
            context: CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator(clock: HLCPhysicalClock { 1_900_000_000_000 })),
        )
        let ordered = reverseOrder ? [deletion[1], deletion[0]] : deletion
        // Apply one tombstone event at a time, exactly as a fetch batch processed one record at
        // a time would, and check the projection is already clear after just the first.
        try store.append([ordered[0]])
        #expect(try store.captures(roomId: roomId).isEmpty, "order reversed=\(reverseOrder): capture should be hidden after the first tombstone event alone")
        try store.append([ordered[1]])
        #expect(try store.captures(roomId: roomId).isEmpty)
    }
}
