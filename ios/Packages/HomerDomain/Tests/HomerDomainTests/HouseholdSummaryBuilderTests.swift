import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

/// docs/briefs/testflight-document-sync-and-household-setup.md: the "multiple households found"
/// chooser's summaries - built here as a pure fold, independent of any discovery transport.

private func envelope(householdId: UUID, streamType: StreamType, streamId: UUID, event: HomerEvent, occurredAt: Date, recordedAt: Date? = nil) -> EventEnvelope {
    EventEnvelope(
        id: UUID(), householdId: householdId, streamType: streamType, streamId: streamId,
        hlc: "000000000001000:00000", deviceId: UUID(), event: event, schemaVersion: 1,
        actor: Actor(kind: .user, id: nil, displayName: nil),
        provenance: [
            Provenance(
                source: SourceRef(kind: .userInput, id: "x", locator: nil),
                extractor: Extractor(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil,
            )
        ],
        proposalId: nil, causationId: UUID(), correlationId: UUID(), occurredAt: occurredAt, recordedAt: recordedAt,
    )
}

private func address(city: String) -> Address {
    Address(line1: "1 Main St", line2: nil, city: city, region: "WA", postalCode: "98101", country: "US", latitude: nil, longitude: nil)
}

@Test func emptyEnvelopeListProducesAnEmptySummaryWithEveryFieldNil() {
    let householdId = UUID()
    let summary = HouseholdSummaryBuilder.build(householdId: householdId, from: [])
    #expect(summary.householdId == householdId)
    #expect(summary.createdAt == nil)
    #expect(summary.destinationCity == nil)
    #expect(summary.latestMoveDateOn == nil)
    #expect(summary.roomCount == 0)
    #expect(summary.documentCount == 0)
}

@Test func summaryCountsRoomsAndDocumentsAndUsesTheRecordedCreationTime() {
    let householdId = UUID()
    let recordedAt = Date(timeIntervalSince1970: 1_700_000_000)
    let envelopes = [
        envelope(
            householdId: householdId, streamType: .household, streamId: householdId,
            event: .householdCreated(HouseholdCreated(type: "household.created", name: nil)),
            occurredAt: Date(timeIntervalSince1970: 1_600_000_000), recordedAt: recordedAt,
        ),
        envelope(
            householdId: householdId, streamType: .household, streamId: householdId,
            event: .roomAdded(RoomAdded(type: "room.added", homeId: UUID(), roomId: UUID(), name: "Kitchen", kind: .kitchen)),
            occurredAt: Date(),
        ),
        envelope(
            householdId: householdId, streamType: .household, streamId: householdId,
            event: .roomAdded(RoomAdded(type: "room.added", homeId: UUID(), roomId: UUID(), name: "Garage", kind: .garage)),
            occurredAt: Date(),
        ),
        envelope(
            householdId: householdId, streamType: .document, streamId: UUID(),
            event: .documentReceived(
                DocumentReceived(
                    type: "document.received", documentId: UUID(), moveId: UUID(), sha256: String(repeating: "a", count: 64),
                    pageCount: 1, byteCount: 10, channel: .fileImport, receivedAt: Date(),
                )
            ),
            occurredAt: Date(),
        ),
    ]

    let summary = HouseholdSummaryBuilder.build(householdId: householdId, from: envelopes)

    // `recordedAt`, not `occurredAt`, is preferred when both are present (the server's creation
    // time is what "created date" should mean for a household this device discovered remotely).
    #expect(summary.createdAt == recordedAt)
    #expect(summary.roomCount == 2)
    #expect(summary.documentCount == 1)
}

@Test func destinationCityComesFromTheLatestMovesOwnDestinationHome() {
    let householdId = UUID()
    let olderDestination = UUID()
    let newerDestination = UUID()

    let envelopes = [
        envelope(
            householdId: householdId, streamType: .household, streamId: householdId,
            event: .homeAdded(HomeAdded(type: "home.added", homeId: olderDestination, address: address(city: "Chicago"), kind: .apartment)),
            occurredAt: Date(),
        ),
        envelope(
            householdId: householdId, streamType: .household, streamId: householdId,
            event: .homeAdded(HomeAdded(type: "home.added", homeId: newerDestination, address: address(city: "Austin"), kind: .house)),
            occurredAt: Date(),
        ),
        envelope(
            householdId: householdId, streamType: .move, streamId: UUID(),
            event: .moveCreated(
                MoveCreated(
                    type: "move.created", moveId: UUID(), originHomeId: UUID(), destinationHomeId: olderDestination,
                    dateWindow: nil, captureIntent: nil,
                )
            ),
            occurredAt: Date(timeIntervalSince1970: 1_000),
        ),
        envelope(
            householdId: householdId, streamType: .move, streamId: UUID(),
            event: .moveCreated(
                MoveCreated(
                    type: "move.created", moveId: UUID(), originHomeId: UUID(), destinationHomeId: newerDestination,
                    dateWindow: nil, captureIntent: nil,
                )
            ),
            occurredAt: Date(timeIntervalSince1970: 2_000),
        ),
    ]

    let summary = HouseholdSummaryBuilder.build(householdId: householdId, from: envelopes)

    #expect(summary.destinationCity == "Austin")
    #expect(summary.latestMoveDateOn == nil)
}

@Test func latestMoveDateIsUsedOnlyWhenTheDestinationCityIsNotReadable() {
    let householdId = UUID()
    let dateWindow = DateWindow(
        earliestOn: CalendarDate(year: 2026, month: 12, day: 1), latestOn: CalendarDate(year: 2026, month: 12, day: 1), flexibility: .exact,
    )
    // No matching `home.added` for `destinationHomeId` - the destination home was never read (or
    // never arrived), so there is no city to show.
    let envelopes = [
        envelope(
            householdId: householdId, streamType: .move, streamId: UUID(),
            event: .moveCreated(
                MoveCreated(
                    type: "move.created", moveId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
                    dateWindow: dateWindow, captureIntent: nil,
                )
            ),
            occurredAt: Date(),
        )
    ]

    let summary = HouseholdSummaryBuilder.build(householdId: householdId, from: envelopes)

    #expect(summary.destinationCity == nil)
    #expect(summary.latestMoveDateOn == CalendarDate(year: 2026, month: 12, day: 1))
}

/// The ordering guarantee this builder exists to provide: a move that happens to sort *before*
/// its own destination home's `home.added` in the fed list (CloudKit delivers a zone's records in
/// no particular order) must still resolve the destination city correctly.
@Test func aMoveSortedBeforeItsOwnDestinationHomeStillResolvesTheCity() {
    let householdId = UUID()
    let destinationHomeId = UUID()

    let envelopes = [
        envelope(
            householdId: householdId, streamType: .move, streamId: UUID(),
            event: .moveCreated(
                MoveCreated(
                    type: "move.created", moveId: UUID(), originHomeId: UUID(), destinationHomeId: destinationHomeId,
                    dateWindow: nil, captureIntent: nil,
                )
            ),
            occurredAt: Date(),
        ),
        envelope(
            householdId: householdId, streamType: .household, streamId: householdId,
            event: .homeAdded(HomeAdded(type: "home.added", homeId: destinationHomeId, address: address(city: "Denver"), kind: .house)),
            occurredAt: Date(),
        ),
    ]

    let summary = HouseholdSummaryBuilder.build(householdId: householdId, from: envelopes)

    #expect(summary.destinationCity == "Denver")
}
