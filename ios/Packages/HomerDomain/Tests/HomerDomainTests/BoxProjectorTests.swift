import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func envelope(boxId: UUID, hlc: String, event: HomerEvent) -> EventEnvelope {
    EventEnvelope(
        id: UUID(), householdId: UUID(), streamType: .box, streamId: boxId,
        hlc: hlc, deviceId: UUID(),
        event: event,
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

private func boxAddedEnvelope(boxId: UUID, hlc: String, homeId: UUID = UUID(), roomId: UUID = UUID(), number: Int = 1, fragile: Bool = false) -> EventEnvelope {
    envelope(
        boxId: boxId, hlc: hlc,
        event: .boxAdded(
            BoxAdded(
                type: "box.added", boxId: boxId, number: number, homeId: homeId, roomId: roomId,
                contentsSummary: "Books", fragile: fragile, captureIds: [], itemIds: [],
            )
        ),
    )
}

private func boxCorrectedEnvelope(boxId: UUID, hlc: String, field: BoxCorrectedField, value: String) -> EventEnvelope {
    envelope(boxId: boxId, hlc: hlc, event: .boxCorrected(BoxCorrected(type: "box.corrected", boxId: boxId, field: field, value: value, previousValue: nil)))
}

private func boxCustodyRecordedEnvelope(boxId: UUID, hlc: String, custodyPoint: BoxCustodyPoint, who: BoxCustodyRecordedWho = .me, occurredAt: Date = Date()) -> EventEnvelope {
    envelope(
        boxId: boxId, hlc: hlc,
        event: .boxCustodyRecorded(BoxCustodyRecorded(type: "box.custody_recorded", boxId: boxId, custodyPoint: custodyPoint, occurredAt: occurredAt, who: who)),
    )
}

private func boxSubjectDeletedEnvelope(boxId: UUID, hlc: String, subjectType: SubjectDeletedSubjectType = .box) -> EventEnvelope {
    envelope(boxId: boxId, hlc: hlc, event: .subjectDeleted(SubjectDeleted(type: "subject.deleted", subjectType: subjectType, subjectId: boxId)))
}

@Test func boxProjectorBuildsFromBoxAdded() {
    let boxId = UUID()
    let homeId = UUID()
    let roomId = UUID()
    let projection = BoxProjector.reduce(nil, applying: boxAddedEnvelope(boxId: boxId, hlc: "000000000001000:00000", homeId: homeId, roomId: roomId, number: 14, fragile: true))
    #expect(projection?.id == boxId)
    #expect(projection?.homeId == homeId)
    #expect(projection?.roomId == roomId)
    #expect(projection?.number == 14)
    #expect(projection?.fragile == true)
    #expect(projection?.contentsSummary == "Books")
    #expect(projection?.custodyByPoint.isEmpty == true)
}

@Test func boxProjectorAppliesCorrectionsByField() {
    let boxId = UUID()
    let newRoomId = UUID()
    let events = EventOrder.sorted([
        boxAddedEnvelope(boxId: boxId, hlc: "000000000001000:00000", number: 1),
        boxCorrectedEnvelope(boxId: boxId, hlc: "000000000002000:00000", field: .number, value: "2"),
        boxCorrectedEnvelope(boxId: boxId, hlc: "000000000003000:00000", field: .roomId, value: newRoomId.uuidString),
        boxCorrectedEnvelope(boxId: boxId, hlc: "000000000004000:00000", field: .fragile, value: "true"),
    ])
    let projection = events.reduce(nil as BoxProjection?) { BoxProjector.reduce($0, applying: $1) }
    #expect(projection?.number == 2)
    #expect(projection?.roomId == newRoomId)
    #expect(projection?.fragile == true)
}

@Test func boxProjectorClearsContentsSummaryOnAnEmptyCorrectionValue() {
    let boxId = UUID()
    let events = EventOrder.sorted([
        boxAddedEnvelope(boxId: boxId, hlc: "000000000001000:00000"),
        boxCorrectedEnvelope(boxId: boxId, hlc: "000000000002000:00000", field: .contentsSummary, value: ""),
    ])
    let projection = events.reduce(nil as BoxProjection?) { BoxProjector.reduce($0, applying: $1) }
    #expect(projection?.contentsSummary == nil)
}

@Test func boxProjectorIgnoresACorrectionForABoxNotYetAdded() {
    let boxId = UUID()
    let orphan = boxCorrectedEnvelope(boxId: boxId, hlc: "000000000001000:00000", field: .number, value: "3")
    #expect(BoxProjector.reduce(nil, applying: orphan) == nil)
}

// --- custody -------------------------------------------------------------------------------------

@Test func boxProjectorRecordsCustodyByPoint() {
    let boxId = UUID()
    let occurredAt = Date()
    let events = EventOrder.sorted([
        boxAddedEnvelope(boxId: boxId, hlc: "000000000001000:00000"),
        boxCustodyRecordedEnvelope(boxId: boxId, hlc: "000000000002000:00000", custodyPoint: .packed, who: .me, occurredAt: occurredAt),
    ])
    let projection = events.reduce(nil as BoxProjection?) { BoxProjector.reduce($0, applying: $1) }
    #expect(projection?.hasReached(.packed) == true)
    #expect(projection?.hasReached(.loaded) == false)
    #expect(projection?.custodyByPoint[.packed]?.who == .me)
}

/// Schema doc comment: "recording the same custody point again... overwrites that point's prior
/// timestamp" - not an immutable history of every tap.
@Test func boxProjectorOverwritesTheSameCustodyPointOnARepeatedRecord() {
    let boxId = UUID()
    let firstTime = Date(timeIntervalSince1970: 1_700_000_000)
    let secondTime = Date(timeIntervalSince1970: 1_700_000_500)
    let events = EventOrder.sorted([
        boxAddedEnvelope(boxId: boxId, hlc: "000000000001000:00000"),
        boxCustodyRecordedEnvelope(boxId: boxId, hlc: "000000000002000:00000", custodyPoint: .opened, who: .me, occurredAt: firstTime),
        boxCustodyRecordedEnvelope(boxId: boxId, hlc: "000000000003000:00000", custodyPoint: .opened, who: .crew, occurredAt: secondTime),
    ])
    let projection = events.reduce(nil as BoxProjection?) { BoxProjector.reduce($0, applying: $1) }
    #expect(projection?.custodyByPoint.count == 1)
    #expect(projection?.custodyByPoint[.opened]?.who == .crew)
    #expect(projection?.custodyByPoint[.opened]?.occurredAt == secondTime)
}

@Test func boxProjectorAccumulatesMultipleDistinctCustodyPoints() {
    let boxId = UUID()
    let events = EventOrder.sorted([
        boxAddedEnvelope(boxId: boxId, hlc: "000000000001000:00000"),
        boxCustodyRecordedEnvelope(boxId: boxId, hlc: "000000000002000:00000", custodyPoint: .packed),
        boxCustodyRecordedEnvelope(boxId: boxId, hlc: "000000000003000:00000", custodyPoint: .loaded),
    ])
    let projection = events.reduce(nil as BoxProjection?) { BoxProjector.reduce($0, applying: $1) }
    #expect(projection?.custodyByPoint.count == 2)
    #expect(projection?.hasReached(.packed) == true)
    #expect(projection?.hasReached(.loaded) == true)
    #expect(projection?.hasReached(.unloaded) == false)
}

// --- deletion --------------------------------------------------------------------------------------

@Test func boxProjectorRemovesTheProjectionOnSubjectDeleted() {
    let boxId = UUID()
    let events = EventOrder.sorted([
        boxAddedEnvelope(boxId: boxId, hlc: "000000000001000:00000"),
        boxSubjectDeletedEnvelope(boxId: boxId, hlc: "000000000002000:00000"),
    ])
    let projection = events.reduce(nil as BoxProjection?) { BoxProjector.reduce($0, applying: $1) }
    #expect(projection == nil)
}

/// Mirrors `documentProjectorIgnoresASubjectDeletedForACaptureSubject`: a tombstone for a
/// *different* subject type must never clear this box's own projection.
@Test func boxProjectorIgnoresASubjectDeletedForADocumentSubject() {
    let boxId = UUID()
    let events = EventOrder.sorted([
        boxAddedEnvelope(boxId: boxId, hlc: "000000000001000:00000"),
        boxSubjectDeletedEnvelope(boxId: boxId, hlc: "000000000002000:00000", subjectType: .document),
    ])
    let projection = events.reduce(nil as BoxProjection?) { BoxProjector.reduce($0, applying: $1) }
    #expect(projection != nil)
}
