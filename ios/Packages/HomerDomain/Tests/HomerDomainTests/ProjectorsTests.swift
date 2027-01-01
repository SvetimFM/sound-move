import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func window(_ day: Int, flexibility: DateWindowFlexibility = .exact) -> DateWindow {
    DateWindow(
        earliestOn: CalendarDate(year: 2026, month: 11, day: day),
        latestOn: CalendarDate(year: 2026, month: 11, day: day),
        flexibility: flexibility,
    )
}

private func dateWindowChanged(
    moveId: UUID, hlc: String, deviceId: UUID = UUID(), day: Int,
) -> EventEnvelope {
    EventEnvelope(
        id: UUID(),
        householdId: UUID(),
        streamType: .move,
        streamId: moveId,
        hlc: hlc,
        deviceId: deviceId,
        event: .moveDateWindowChanged(
            MoveDateWindowChanged(type: "move.date_window_changed", moveId: moveId, dateWindow: window(day), reason: nil)
        ),
        schemaVersion: 1,
        actor: Actor(kind: .user, id: nil, displayName: nil),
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

private func moveCreated(moveId: UUID, hlc: String, deviceId: UUID = UUID()) -> EventEnvelope {
    let householdId = UUID()
    return EventEnvelope(
        id: UUID(),
        householdId: householdId,
        streamType: .move,
        streamId: moveId,
        hlc: hlc,
        deviceId: deviceId,
        event: .moveCreated(
            MoveCreated(
                type: "move.created", moveId: moveId, originHomeId: UUID(), destinationHomeId: UUID(),
                dateWindow: window(1), captureIntent: .scanHome,
            )
        ),
        schemaVersion: 1,
        actor: Actor(kind: .user, id: nil, displayName: nil),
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

// --- HouseholdProjector / HomeProjector -------------------------------------------------------

@Test func householdProjectorBuildsFromHouseholdCreated() {
    let householdId = UUID()
    let envelope = EventEnvelope(
        id: UUID(), householdId: householdId, streamType: .household, streamId: householdId,
        hlc: "000000000001000:00000", deviceId: UUID(),
        event: .householdCreated(HouseholdCreated(type: "household.created", name: "The Riveras")),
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

    let state = HouseholdProjector.reduce(nil, applying: envelope)
    #expect(state == HouseholdProjection(id: householdId, name: "The Riveras"))
}

@Test func homeProjectorAccumulatesMultipleHomesById() {
    let householdId = UUID()
    let address = Address(
        line1: "1 Main St", line2: nil, city: "Springfield", region: "OR", postalCode: "97403",
        country: "US", latitude: nil, longitude: nil,
    )
    func homeAdded(homeId: UUID) -> EventEnvelope {
        EventEnvelope(
            id: UUID(), householdId: householdId, streamType: .household, streamId: householdId,
            hlc: "000000000001000:00000", deviceId: UUID(),
            event: .homeAdded(HomeAdded(type: "home.added", homeId: homeId, address: address, kind: .house)),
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

    let home1 = UUID()
    let home2 = UUID()
    var state: [UUID: HomeProjection] = [:]
    state = HomeProjector.reduce(state, applying: homeAdded(homeId: home1))
    state = HomeProjector.reduce(state, applying: homeAdded(homeId: home2))

    #expect(state.count == 2)
    #expect(state[home1]?.id == home1)
    #expect(state[home2]?.id == home2)
}

@Test func roomProjectorAccumulatesMultipleRoomsById() {
    let householdId = UUID()
    let homeId = UUID()
    func roomAdded(roomId: UUID, name: String) -> EventEnvelope {
        EventEnvelope(
            id: UUID(), householdId: householdId, streamType: .household, streamId: householdId,
            hlc: "000000000001000:00000", deviceId: UUID(),
            event: .roomAdded(RoomAdded(type: "room.added", homeId: homeId, roomId: roomId, name: name, kind: .bedroom)),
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

    let room1 = UUID()
    let room2 = UUID()
    var state: [UUID: RoomProjection] = [:]
    state = RoomProjector.reduce(state, applying: roomAdded(roomId: room1, name: "Kitchen"))
    state = RoomProjector.reduce(state, applying: roomAdded(roomId: room2, name: "Garage"))

    #expect(state.count == 2)
    #expect(state[room1]?.name == "Kitchen")
    #expect(state[room2]?.name == "Garage")
}

// --- CaptureProjector: added then deleted ------------------------------------------------------

private func captureAdded(captureId: UUID, hlc: String) -> EventEnvelope {
    EventEnvelope(
        id: UUID(), householdId: UUID(), streamType: .capture, streamId: captureId,
        hlc: hlc, deviceId: UUID(),
        event: .captureAdded(
            CaptureAdded(
                type: "capture.added", captureId: captureId, homeId: UUID(), roomId: UUID(), moveId: nil,
                mediaType: .heic, widthPx: 2048, heightPx: 1536, byteCount: 1000,
                sha256: String(repeating: "ab", count: 32), takenAt: Date(), custodyPoint: .survey, source: .camera,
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

private func captureDeleted(captureId: UUID, hlc: String) -> EventEnvelope {
    EventEnvelope(
        id: UUID(), householdId: UUID(), streamType: .capture, streamId: captureId,
        hlc: hlc, deviceId: UUID(),
        event: .captureDeleted(CaptureDeleted(type: "capture.deleted", captureId: captureId)),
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

@Test func captureProjectorBuildsFromCaptureAdded() {
    let captureId = UUID()
    let projection = CaptureProjector.reduce(nil, applying: captureAdded(captureId: captureId, hlc: "000000000001000:00000"))
    #expect(projection?.id == captureId)
    #expect(projection?.mediaType == .heic)
}

@Test func captureProjectorRemovesTheProjectionOnCaptureDeleted() {
    let captureId = UUID()
    let events = EventOrder.sorted([
        captureAdded(captureId: captureId, hlc: "000000000001000:00000"),
        captureDeleted(captureId: captureId, hlc: "000000000002000:00000"),
    ])
    let projection = events.reduce(nil as CaptureProjection?) { CaptureProjector.reduce($0, applying: $1) }
    #expect(projection == nil)
}

// --- DocumentProjector: subject.deleted removes the projection (docs/briefs/testflight-
// document-sync-and-household-setup.md) ---------------------------------------------------------

private func documentReceived(documentId: UUID, hlc: String) -> EventEnvelope {
    EventEnvelope(
        id: UUID(), householdId: UUID(), streamType: .document, streamId: documentId,
        hlc: hlc, deviceId: UUID(),
        event: .documentReceived(
            DocumentReceived(
                type: "document.received", documentId: documentId, moveId: UUID(), sha256: String(repeating: "ab", count: 32),
                pageCount: 1, byteCount: 1000, channel: .fileImport, receivedAt: Date(),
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

private func documentSubjectDeleted(documentId: UUID, hlc: String) -> EventEnvelope {
    EventEnvelope(
        id: UUID(), householdId: UUID(), streamType: .document, streamId: documentId,
        hlc: hlc, deviceId: UUID(),
        event: .subjectDeleted(SubjectDeleted(type: "subject.deleted", subjectType: .document, subjectId: documentId)),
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

@Test func documentProjectorRemovesTheProjectionOnSubjectDeleted() {
    let documentId = UUID()
    let events = EventOrder.sorted([
        documentReceived(documentId: documentId, hlc: "000000000001000:00000"),
        documentSubjectDeleted(documentId: documentId, hlc: "000000000002000:00000"),
    ])
    let projection = events.reduce(nil as DocumentProjection?) { DocumentProjector.reduce($0, applying: $1) }
    #expect(projection == nil)
}

/// A capture's own `subject.deleted` must never be mistaken for a document's - `DocumentProjector`
/// only reacts to `subjectType == .document`.
@Test func documentProjectorIgnoresASubjectDeletedForACaptureSubject() {
    let documentId = UUID()
    let received = documentReceived(documentId: documentId, hlc: "000000000001000:00000")
    var captureSubjectDeleted = documentSubjectDeleted(documentId: documentId, hlc: "000000000002000:00000")
    captureSubjectDeleted = EventEnvelope(
        id: captureSubjectDeleted.id, householdId: captureSubjectDeleted.householdId, streamType: .document, streamId: documentId,
        hlc: captureSubjectDeleted.hlc, deviceId: captureSubjectDeleted.deviceId,
        event: .subjectDeleted(SubjectDeleted(type: "subject.deleted", subjectType: .capture, subjectId: documentId)),
        schemaVersion: 1, actor: captureSubjectDeleted.actor, provenance: captureSubjectDeleted.provenance,
        proposalId: nil, causationId: UUID(), correlationId: UUID(), occurredAt: Date(), recordedAt: nil,
    )

    let projection = [received, captureSubjectDeleted].reduce(nil as DocumentProjection?) { DocumentProjector.reduce($0, applying: $1) }
    #expect(projection != nil)
}

// --- MoveProjector: deterministic ordering, "later wins" --------------------------------------

@Test func moveProjectorAppliesCreatedThenDateWindowChanges() {
    let moveId = UUID()
    let events = EventOrder.sorted([
        moveCreated(moveId: moveId, hlc: "000000000001000:00000"),
        dateWindowChanged(moveId: moveId, hlc: "000000000002000:00000", day: 10),
    ])
    let projection = events.reduce(nil as MoveProjection?) { MoveProjector.reduce($0, applying: $1) }
    #expect(projection?.dateWindow == window(10))
}

@Test func laterConflictingDateWindowWinsRegardlessOfInsertionOrder() {
    let moveId = UUID()
    let created = moveCreated(moveId: moveId, hlc: "000000000001000:00000")
    let fromDeviceA = dateWindowChanged(moveId: moveId, hlc: "000000000002000:00000", day: 10)
    let fromDeviceBLater = dateWindowChanged(moveId: moveId, hlc: "000000000003000:00000", day: 20)

    // Folding in *array* order (not yet sorted) gives the wrong answer - this is exactly why
    // HomerData must always sort by EventOrder before folding.
    let unsorted = [created, fromDeviceBLater, fromDeviceA]
    let wrongResult = unsorted.reduce(nil as MoveProjection?) { MoveProjector.reduce($0, applying: $1) }
    #expect(wrongResult?.dateWindow == window(10))  // fromDeviceA applied last in this (wrong) order

    // Folding in EventOrder's canonical order, regardless of how the events arrived, gives the
    // event with the greatest (hlc, deviceId, id) - fromDeviceBLater - the final say.
    for inputOrder in [[created, fromDeviceA, fromDeviceBLater], [fromDeviceBLater, created, fromDeviceA], [fromDeviceA, fromDeviceBLater, created]] {
        let sorted = EventOrder.sorted(inputOrder)
        let projection = sorted.reduce(nil as MoveProjection?) { MoveProjector.reduce($0, applying: $1) }
        #expect(projection?.dateWindow == window(20))
    }
}

@Test func moveProjectorIgnoresADateWindowChangeForAMoveNotYetCreated() {
    let moveId = UUID()
    let orphanChange = dateWindowChanged(moveId: moveId, hlc: "000000000001000:00000", day: 5)
    let projection = MoveProjector.reduce(nil, applying: orphanChange)
    #expect(projection == nil)
}

// --- ItemProjector (docs/briefs/phase-1c-inventory-review.md) ---------------------------------

private func itemAddedEnvelope(itemId: UUID, hlc: String, homeId: UUID = UUID(), roomId: UUID = UUID()) -> EventEnvelope {
    let volume = VolumeRange(lowCuFt: 30, highCuFt: 45, confidence: 0.6, method: "inventory_from_capture")
    let weight = WeightRange(lowLb: 100, highLb: 180, confidence: 0.6, method: "inventory_from_capture")
    return EventEnvelope(
        id: UUID(), householdId: UUID(), streamType: .item, streamId: itemId,
        hlc: hlc, deviceId: UUID(),
        event: .itemAdded(
            ItemAdded(
                type: "item.added", itemId: itemId, label: "Blue sofa", category: .furniture, quantity: 1,
                quantityIsEstimate: false, volume: volume, weight: weight, dimensionRange: nil, fragile: false,
                disassemblyNotes: nil, homeId: homeId, roomId: roomId,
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

private func itemCorrectedEnvelope(itemId: UUID, hlc: String, field: ItemCorrectedField, value: String) -> EventEnvelope {
    EventEnvelope(
        id: UUID(), householdId: UUID(), streamType: .item, streamId: itemId,
        hlc: hlc, deviceId: UUID(),
        event: .itemCorrected(ItemCorrected(type: "item.corrected", itemId: itemId, field: field, value: value, previousValue: nil)),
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

@Test func itemProjectorBuildsFromItemAdded() {
    let itemId = UUID()
    let homeId = UUID()
    let roomId = UUID()
    let projection = ItemProjector.reduce(nil, applying: itemAddedEnvelope(itemId: itemId, hlc: "000000000001000:00000", homeId: homeId, roomId: roomId))
    #expect(projection?.id == itemId)
    #expect(projection?.homeId == homeId)
    #expect(projection?.roomId == roomId)
    #expect(projection?.label == "Blue sofa")
    #expect(projection?.quantity == 1)
}

@Test func itemProjectorAppliesCorrectionsByField() {
    let itemId = UUID()
    let events = EventOrder.sorted([
        itemAddedEnvelope(itemId: itemId, hlc: "000000000001000:00000"),
        itemCorrectedEnvelope(itemId: itemId, hlc: "000000000002000:00000", field: .quantity, value: "3"),
        itemCorrectedEnvelope(itemId: itemId, hlc: "000000000003000:00000", field: .label, value: "Gray sofa"),
    ])
    let projection = events.reduce(nil as ItemProjection?) { ItemProjector.reduce($0, applying: $1) }
    #expect(projection?.quantity == 3)
    #expect(projection?.label == "Gray sofa")
    // Category untouched by the quantity/label corrections above.
    #expect(projection?.category == .furniture)
}

// Fix round 1 item 1: the edit sheet lets the user edit or clear an already-confirmed item's
// disassemblyNotes, the same way it already does for label/category/quantity.
@Test func itemProjectorAppliesADisassemblyNotesCorrection() {
    let itemId = UUID()
    let events = EventOrder.sorted([
        itemAddedEnvelope(itemId: itemId, hlc: "000000000001000:00000"),
        itemCorrectedEnvelope(itemId: itemId, hlc: "000000000002000:00000", field: .disassemblyNotes, value: "Legs detach for transport"),
    ])
    let projection = events.reduce(nil as ItemProjection?) { ItemProjector.reduce($0, applying: $1) }
    #expect(projection?.disassemblyNotes == "Legs detach for transport")
}

@Test func itemProjectorClearsDisassemblyNotesOnAnEmptyCorrectionValue() {
    let itemId = UUID()
    let events = EventOrder.sorted([
        itemAddedEnvelope(itemId: itemId, hlc: "000000000001000:00000"),
        itemCorrectedEnvelope(itemId: itemId, hlc: "000000000002000:00000", field: .disassemblyNotes, value: "Legs detach"),
        itemCorrectedEnvelope(itemId: itemId, hlc: "000000000003000:00000", field: .disassemblyNotes, value: ""),
    ])
    let projection = events.reduce(nil as ItemProjection?) { ItemProjector.reduce($0, applying: $1) }
    #expect(projection?.disassemblyNotes == nil)
}

@Test func itemProjectorIgnoresACorrectionForAnItemNotYetAdded() {
    let itemId = UUID()
    let orphanCorrection = itemCorrectedEnvelope(itemId: itemId, hlc: "000000000001000:00000", field: .quantity, value: "3")
    let projection = ItemProjector.reduce(nil, applying: orphanCorrection)
    #expect(projection == nil)
}
