import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

private let deviceId = UUID()
private let hlcGenerator = HLCGenerator()

private func context(commandId: UUID = UUID()) -> CommandContext {
    CommandContext(commandId: commandId, deviceId: deviceId, hlcGenerator: hlcGenerator)
}

/// The full box stream, end to end through `HouseholdStore` - `box.added` -> `box.corrected` ->
/// `box.custody_recorded`, each folded by `BoxProjector` into one `BoxProjection` row (docs/briefs/
/// phase-2d-diy-and-container-moves.md part 2d-2). Exercises the real `BoxCommands`, not a
/// hand-built envelope.
@Test func appendAndProjectABoxThroughItsWholeLifecycle() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let homeId = UUID()
    let roomId = UUID()

    let (boxId, addedEnvelope) = try BoxCommands.addBox(
        householdId: householdId, homeId: homeId, roomId: roomId, number: 14, contentsSummary: "Books",
        fragile: false, captureIds: [], itemIds: [], context: context(),
    )
    try store.append([addedEnvelope])

    var box = try store.box(id: boxId)
    #expect(box?.number == 14)
    #expect(box?.fragile == false)

    let correctedEnvelope = try BoxCommands.correctBox(householdId: householdId, boxId: boxId, field: .fragile, value: "true", previousValue: "false", context: context())
    try store.append([correctedEnvelope])

    box = try store.box(id: boxId)
    #expect(box?.fragile == true)

    let custodyEnvelope = try BoxCommands.recordBoxCustody(householdId: householdId, boxId: boxId, custodyPoint: .packed, who: .me, occurredAt: Date(), context: context())
    try store.append([custodyEnvelope])

    box = try store.box(id: boxId)
    #expect(box?.hasReached(.packed) == true)
    #expect(box?.hasReached(.loaded) == false)
}

@Test func boxesFilterByHomeAndByRoom() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let homeId = UUID()
    let roomA = UUID()
    let roomB = UUID()

    let (_, envelopeA) = try BoxCommands.addBox(householdId: householdId, homeId: homeId, roomId: roomA, number: 1, contentsSummary: nil, fragile: false, captureIds: [], itemIds: [], context: context())
    let (_, envelopeB) = try BoxCommands.addBox(householdId: householdId, homeId: homeId, roomId: roomB, number: 2, contentsSummary: nil, fragile: false, captureIds: [], itemIds: [], context: context())
    try store.append([envelopeA, envelopeB])

    #expect(try store.boxes(homeId: homeId).count == 2)
    #expect(try store.boxes(roomId: roomA).count == 1)
    #expect(try store.boxes(roomId: roomA).first?.number == 1)
}

/// `BoxRow.captureIdsJSON`/`itemIdsJSON`/`custodyJSON` round-trip through a full close-and-reopen
/// of the on-disk database (not just the in-memory store every other test here uses), proving the
/// v18 migration's columns persist correctly.
@Test func boxPersistsAcrossAStoreReopen() throws {
    let path = NSTemporaryDirectory() + "homer-test-\(UUID().uuidString).sqlite"
    defer { try? FileManager.default.removeItem(atPath: path) }

    let householdId = UUID()
    let boxId: UUID
    let itemId = UUID()
    do {
        let store = try HouseholdStore(path: path)
        let (addedBoxId, envelope) = try BoxCommands.addBox(
            householdId: householdId, homeId: UUID(), roomId: UUID(), number: 7, contentsSummary: "Kitchen odds and ends",
            fragile: true, captureIds: [], itemIds: [itemId], context: context(),
        )
        try store.append([envelope])
        boxId = addedBoxId
        let custody = try BoxCommands.recordBoxCustody(householdId: householdId, boxId: boxId, custodyPoint: .loaded, who: .crew, occurredAt: Date(), context: context())
        try store.append([custody])
    }

    let reopened = try HouseholdStore(path: path)
    let box = try reopened.box(id: boxId)
    #expect(box?.number == 7)
    #expect(box?.contentsSummary == "Kitchen odds and ends")
    #expect(box?.itemIds == [itemId])
    #expect(box?.hasReached(.loaded) == true)
    #expect(box?.custodyByPoint[.loaded]?.who == .crew)
}

// --- deletion: local + CloudKit propagation (SECURITY_BAR item 9) -----------------------------

private func makeHouseholdWithOneBox(cloud: InMemoryCloud) throws -> (
    store: HouseholdStore, syncer: HouseholdSyncer, householdId: UUID, boxId: UUID, hlcGen: HLCGenerator, deviceId: UUID,
) {
    let keyStore = InMemoryHouseholdKeyStore()
    let store = try HouseholdStore()
    let syncer = HouseholdSyncer(
        store: store, transport: InMemorySyncTransport(cloud: cloud), keyStore: keyStore,
        blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )
    let hlcGen = HLCGenerator()
    let deviceId = UUID()
    func ctx() -> CommandContext { CommandContext(deviceId: deviceId, hlc: hlcGen.now()) }

    let householdEnvelopes = try Commands.createHousehold(context: ctx())
    try store.append(householdEnvelopes)
    let householdId = householdEnvelopes[0].householdId

    let (boxId, boxEnvelope) = try BoxCommands.addBox(
        householdId: householdId, homeId: UUID(), roomId: UUID(), number: 1, contentsSummary: "Linens",
        fragile: false, captureIds: [], itemIds: [], context: ctx(),
    )
    try store.append([boxEnvelope])
    let custody = try BoxCommands.recordBoxCustody(householdId: householdId, boxId: boxId, custodyPoint: .packed, who: .me, occurredAt: Date(), context: ctx())
    try store.append([custody])

    return (store, syncer, householdId, boxId, hlcGen, deviceId)
}

/// `documentDeletionPropagatesToTheCloudRecordAndToOtherDevices`'s exact counterpart for boxes -
/// a device that already has the box purges it locally on learning of the deletion, and a
/// brand-new device never sees `box.added` or `box.custody_recorded` at all, only the tombstone.
@Test func boxDeletionPropagatesToTheCloudRecordAndToOtherDevices() async throws {
    let cloud = InMemoryCloud()
    let (store, syncer, householdId, boxId, hlcGen, deviceId) = try makeHouseholdWithOneBox(cloud: cloud)
    try await syncer.syncOnce()

    #expect(try store.envelopes(streamId: boxId).count == 2)  // added, custody_recorded

    // A second device catches up before the deletion.
    let observerStore = try HouseholdStore()
    let observerSyncer = HouseholdSyncer(
        store: observerStore, transport: InMemorySyncTransport(cloud: cloud), keyStore: InMemoryHouseholdKeyStore(),
        blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )
    try await observerSyncer.syncOnce()
    #expect(try observerStore.box(id: boxId) != nil)

    try syncer.deleteBox(householdId: householdId, boxId: boxId, context: CommandContext(deviceId: deviceId, hlc: hlcGen.now()))

    // Locally: only the tombstone survives.
    let remainingEvents = try store.envelopes(streamId: boxId).map(\.event)
    #expect(remainingEvents.count == 1)
    #expect(remainingEvents.allSatisfy { if case .subjectDeleted = $0 { return true } else { return false } })
    #expect(try store.box(id: boxId) == nil)

    try await syncer.syncOnce()  // propagates every event deletion

    try await observerSyncer.syncOnce()
    #expect(try observerStore.box(id: boxId) == nil)

    // A brand-new (third) device, syncing from scratch, sees only the tombstone.
    let freshStore = try HouseholdStore()
    let freshSyncer = HouseholdSyncer(
        store: freshStore, transport: InMemorySyncTransport(cloud: cloud), keyStore: InMemoryHouseholdKeyStore(),
        blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )
    try await freshSyncer.syncOnce()
    let freshEvents = try freshStore.envelopes(streamId: boxId).map(\.event)
    #expect(freshEvents.count == 1)
    #expect(freshEvents.allSatisfy { if case .subjectDeleted = $0 { return true } else { return false } })
    #expect(try freshStore.box(id: boxId) == nil)
    _ = householdId
}

@Test func wipeLocalHouseholdCompletelyRemovesBoxRows() throws {
    let store = try HouseholdStore()
    let householdEnvelopes = try Commands.createHousehold(context: context())
    try store.append(householdEnvelopes)
    let householdId = householdEnvelopes[0].householdId

    let (boxId, envelope) = try BoxCommands.addBox(householdId: householdId, homeId: UUID(), roomId: UUID(), number: 1, contentsSummary: nil, fragile: false, captureIds: [], itemIds: [], context: context())
    try store.append([envelope])
    #expect(try store.box(id: boxId) != nil)

    try store.wipeLocalHouseholdCompletely(
        householdId: householdId, captureBlobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
        keyStore: InMemoryHouseholdKeyStore(),
    )
    #expect(try store.box(id: boxId) == nil)
}

// --- BoxManifest, end to end through real store reads ------------------------------------------

// --- late-arriving events after a tombstone (fix round 1 finding 3) ----------------------------

/// Mirrors `CaptureLifecycleTests.lateCaptureAddedIsNeverInsertedOnceEitherTombstoneIsKnown`: a
/// box has only one tombstone shape (`subject.deleted` - `BoxCommands.deleteBox`'s own doc
/// comment explains why, unlike a capture's paired `capture.deleted`/`subject.deleted`), so there
/// is no tombstone-order permutation to cover here, just the one case - a sync batch delivering
/// the tombstone before either `box.added` or `box.custody_recorded` for the same stream, which
/// `HouseholdStore.appendOne`'s box guard (docs/architecture/domain-model.md "Box numbering") is
/// supposed to drop rather than resurrect a physically-purged stream (ADR-0007).
@Test func lateBoxEventsAreNeverInsertedOnceTheTombstoneIsKnown() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let homeId = UUID()
    let roomId = UUID()

    let (boxId, addedEnvelope) = try BoxCommands.addBox(
        householdId: householdId, homeId: homeId, roomId: roomId, number: 1, contentsSummary: nil,
        fragile: false, captureIds: [], itemIds: [], context: context(),
    )
    let custodyEnvelope = try BoxCommands.recordBoxCustody(
        householdId: householdId, boxId: boxId, custodyPoint: .packed, who: .me, occurredAt: Date(), context: context(),
    )
    let tombstoneEnvelope = try BoxCommands.deleteBox(householdId: householdId, boxId: boxId, context: context())

    // The tombstone arrives first (as if this device only ever sees the box after it was already
    // deleted elsewhere), then the late `added` and `custody_recorded`.
    try store.append([tombstoneEnvelope])
    try store.append([addedEnvelope])
    try store.append([custodyEnvelope])

    #expect(try store.box(id: boxId) == nil)
    let events = try store.envelopes(streamId: boxId)
    #expect(events.count == 1)  // only the tombstone - neither late event was ever inserted
    for event in events {
        if case .subjectDeleted = event.event {} else {
            Issue.record("box.added/box.custody_recorded must never be inserted once the tombstone is known")
        }
    }
}

@Test func boxManifestUnaccountedCountsReflectRealStoreState() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let homeId = UUID()
    let roomId = UUID()

    for number in 1...3 {
        let (boxId, envelope) = try BoxCommands.addBox(householdId: householdId, homeId: homeId, roomId: roomId, number: number, contentsSummary: nil, fragile: false, captureIds: [], itemIds: [], context: context())
        try store.append([envelope])
        if number != 3 {
            let custody = try BoxCommands.recordBoxCustody(householdId: householdId, boxId: boxId, custodyPoint: .unloaded, who: .me, occurredAt: Date(), context: context())
            try store.append([custody])
        }
    }

    let boxes = try store.boxes(homeId: homeId)
    #expect(BoxManifest.unaccountedCount(boxes, at: .unloaded) == 1)
    #expect(BoxManifest.accountedCount(boxes, at: .unloaded) == 2)
}

// --- HouseholdStore.correctBox / recordBoxCustody validation (fix round 1 findings 1 and 4) ----

/// Finding 1: before this fix, `AppEnvironment.correctBox` built and committed a `box.corrected`
/// event for any `boxId` at all, with no check that it named a box that actually exists -
/// `BoxProjector.applyCorrection`'s own defensive guard made it a silent no-op instead of a
/// visible error. The check now lives in `HouseholdStore.correctBox` itself, so it's provable
/// here without any app-target code (CLAUDE.md "No logic in the app target").
@Test func correctBoxThrowsBoxNotFoundForAnUnknownBox() throws {
    let store = try HouseholdStore()
    #expect(throws: BoxCommandError.boxNotFound) {
        _ = try store.correctBox(
            householdId: UUID(), boxId: UUID(), field: .fragile, value: "true", previousValue: "false", context: context(),
        )
    }
}

/// Same check, for a box that existed but was deleted - `box(id:)` returns `nil` for either case,
/// so the existence check catches both the same way.
@Test func correctBoxThrowsBoxNotFoundForADeletedBox() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let (boxId, addedEnvelope) = try BoxCommands.addBox(
        householdId: householdId, homeId: UUID(), roomId: UUID(), number: 1, contentsSummary: nil,
        fragile: false, captureIds: [], itemIds: [], context: context(),
    )
    try store.append([addedEnvelope])
    try store.append([try BoxCommands.deleteBox(householdId: householdId, boxId: boxId, context: context())])

    #expect(throws: BoxCommandError.boxNotFound) {
        _ = try store.correctBox(
            householdId: householdId, boxId: boxId, field: .fragile, value: "true", previousValue: "false", context: context(),
        )
    }
}

/// `recordBoxCustody`'s own counterpart to the two tests above.
@Test func recordBoxCustodyThrowsBoxNotFoundForAnUnknownBox() throws {
    let store = try HouseholdStore()
    #expect(throws: BoxCommandError.boxNotFound) {
        _ = try store.recordBoxCustody(
            householdId: UUID(), boxId: UUID(), custodyPoint: .packed, who: .me, occurredAt: Date(), context: context(),
        )
    }
}

@Test func recordBoxCustodyThrowsBoxNotFoundForADeletedBox() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let (boxId, addedEnvelope) = try BoxCommands.addBox(
        householdId: householdId, homeId: UUID(), roomId: UUID(), number: 1, contentsSummary: nil,
        fragile: false, captureIds: [], itemIds: [], context: context(),
    )
    try store.append([addedEnvelope])
    try store.append([try BoxCommands.deleteBox(householdId: householdId, boxId: boxId, context: context())])

    #expect(throws: BoxCommandError.boxNotFound) {
        _ = try store.recordBoxCustody(
            householdId: householdId, boxId: boxId, custodyPoint: .packed, who: .me, occurredAt: Date(), context: context(),
        )
    }
}

/// A correction that passes the existence check still commits normally - the happy path these
/// four `boxNotFound` tests don't themselves cover.
@Test func correctBoxCommitsNormallyForAnExistingBox() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let (boxId, addedEnvelope) = try BoxCommands.addBox(
        householdId: householdId, homeId: UUID(), roomId: UUID(), number: 1, contentsSummary: nil,
        fragile: false, captureIds: [], itemIds: [], context: context(),
    )
    try store.append([addedEnvelope])

    _ = try store.correctBox(
        householdId: householdId, boxId: boxId, field: .fragile, value: "true", previousValue: "false", context: context(),
    )
    #expect(try store.box(id: boxId)?.fragile == true)
}

/// Finding 4, `field: .number`: `BoxCorrected.value` is a free-text string shared by every
/// correctable field, so no single JSON schema bound can constrain it the way `BoxAdded.number`'s
/// own `minimum`/`maximum` do - this is the one place that bound is actually enforced for a
/// correction.
@Test func correctBoxRejectsANumberOutOfBounds() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let (boxId, addedEnvelope) = try BoxCommands.addBox(
        householdId: householdId, homeId: UUID(), roomId: UUID(), number: 1, contentsSummary: nil,
        fragile: false, captureIds: [], itemIds: [], context: context(),
    )
    try store.append([addedEnvelope])

    for badValue in ["0", "10000", "not a number", "-5"] {
        #expect(throws: CommandError.boxNumberOutOfRange(value: badValue)) {
            _ = try store.correctBox(
                householdId: householdId, boxId: boxId, field: .number, value: badValue, previousValue: "1", context: context(),
            )
        }
    }
    // Untouched by the rejected corrections above.
    #expect(try store.box(id: boxId)?.number == 1)

    // A value inside the bound still commits normally.
    _ = try store.correctBox(
        householdId: householdId, boxId: boxId, field: .number, value: "9999", previousValue: "1", context: context(),
    )
    #expect(try store.box(id: boxId)?.number == 9999)
}

/// Finding 4, `field: .roomId`: the corrected value must name a room that still exists - neither
/// a malformed id nor a well-formed, but unknown, id passes, while a real room's id does.
@Test func correctBoxRejectsARoomIdThatDoesNotExist() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let homeId = UUID()
    let originalRoomId = UUID()

    let roomCommandId = UUID()
    let newRoomId = DeterministicID.derive(from: roomCommandId, index: 0)
    try store.append(try Commands.addRoom(householdId: householdId, homeId: homeId, name: "Kitchen", kind: .kitchen, context: context(commandId: roomCommandId)))

    let (boxId, addedEnvelope) = try BoxCommands.addBox(
        householdId: householdId, homeId: homeId, roomId: originalRoomId, number: 1, contentsSummary: nil,
        fragile: false, captureIds: [], itemIds: [], context: context(),
    )
    try store.append([addedEnvelope])

    let unknownRoomId = UUID()
    #expect(throws: CommandError.boxRoomNotFound(value: "not-a-uuid")) {
        _ = try store.correctBox(
            householdId: householdId, boxId: boxId, field: .roomId, value: "not-a-uuid", previousValue: nil, context: context(),
        )
    }
    #expect(throws: CommandError.boxRoomNotFound(value: unknownRoomId.uuidString)) {
        _ = try store.correctBox(
            householdId: householdId, boxId: boxId, field: .roomId, value: unknownRoomId.uuidString, previousValue: nil, context: context(),
        )
    }
    #expect(try store.box(id: boxId)?.roomId == originalRoomId)  // untouched by the rejections above

    // A room that genuinely exists in this home still commits normally.
    _ = try store.correctBox(
        householdId: householdId, boxId: boxId, field: .roomId, value: newRoomId.uuidString, previousValue: originalRoomId.uuidString,
        context: context(),
    )
    #expect(try store.box(id: boxId)?.roomId == newRoomId)
}
