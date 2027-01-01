import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

private func moveCreatedEnvelope(householdId: UUID, moveId: UUID, hlc: String, deviceId: UUID) -> EventEnvelope {
    EventEnvelope(
        id: UUID(), householdId: householdId, streamType: .move, streamId: moveId,
        hlc: hlc, deviceId: deviceId,
        event: .moveCreated(
            MoveCreated(
                type: "move.created", moveId: moveId, originHomeId: UUID(), destinationHomeId: UUID(),
                dateWindow: nil, captureIntent: nil,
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

private func dateWindowChangedEnvelope(
    householdId: UUID, moveId: UUID, hlc: String, deviceId: UUID, day: Int,
) -> EventEnvelope {
    EventEnvelope(
        id: UUID(), householdId: householdId, streamType: .move, streamId: moveId,
        hlc: hlc, deviceId: deviceId,
        event: .moveDateWindowChanged(
            MoveDateWindowChanged(
                type: "move.date_window_changed", moveId: moveId,
                dateWindow: DateWindow(
                    earliestOn: CalendarDate(year: 2026, month: 11, day: day),
                    latestOn: CalendarDate(year: 2026, month: 11, day: day),
                    flexibility: .exact,
                ),
                reason: nil,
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

/// Inserting an event that sorts *before* events already applied to its stream must trigger a
/// full rebuild of that stream's projections, so the end state is always "fold every event for
/// this stream in EventOrder" - regardless of the order `append` was actually called in
/// (docs/briefs/phase-1a-household-log-and-sync.md deliverable 3; domain-model.md "a later
/// conflicting date window wins").
@Test func rebuildsWhenALateArrivalSortsBeforeAlreadyAppliedEvents() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveId = UUID()
    let deviceA = UUID()
    let deviceB = UUID()

    let created = moveCreatedEnvelope(householdId: householdId, moveId: moveId, hlc: "000000000001000:00000", deviceId: deviceA)
    let fromA = dateWindowChangedEnvelope(householdId: householdId, moveId: moveId, hlc: "000000000003000:00000", deviceId: deviceA, day: 20)
    let fromB = dateWindowChangedEnvelope(householdId: householdId, moveId: moveId, hlc: "000000000002000:00000", deviceId: deviceB, day: 10)

    // Append in physical arrival order: created, then the *later*-hlc change (a pure append,
    // sorts last), then the *earlier*-hlc change (arrives late, sorts in the middle - this is
    // the out-of-order case that must trigger a rebuild).
    try store.append([created])
    try store.append([fromA])
    #expect(try store.move(id: moveId)?.dateWindow?.earliestOn.day == 20)

    try store.append([fromB])

    // fromA has the greatest (hlc, deviceId, id) of the three, so it must still have the final
    // say after the rebuild, even though fromB physically arrived last.
    let final = try store.move(id: moveId)
    #expect(final?.dateWindow?.earliestOn.day == 20)

    // And the rebuild didn't lose or duplicate anything.
    let streamEvents = try store.envelopes(streamId: moveId)
    #expect(streamEvents.count == 3)
    #expect(streamEvents.map(\.id) == [created.id, fromB.id, fromA.id])  // EventOrder
}

/// The same three events, appended in every possible order, must always converge to the same
/// final projection - the point of folding in `EventOrder` rather than arrival order.
@Test func finalProjectionIsIndependentOfAppendOrder() throws {
    let householdId = UUID()
    let moveId = UUID()
    let deviceA = UUID()
    let deviceB = UUID()
    let deviceC = UUID()

    let created = moveCreatedEnvelope(householdId: householdId, moveId: moveId, hlc: "000000000001000:00000", deviceId: deviceA)
    let changeA = dateWindowChangedEnvelope(householdId: householdId, moveId: moveId, hlc: "000000000002000:00000", deviceId: deviceB, day: 10)
    let changeB = dateWindowChangedEnvelope(householdId: householdId, moveId: moveId, hlc: "000000000003000:00000", deviceId: deviceC, day: 20)
    let all = [created, changeA, changeB]

    let orderings: [[EventEnvelope]] = [
        [created, changeA, changeB],
        [created, changeB, changeA],
        [changeB, changeA, created],
        [changeA, created, changeB],
        [changeB, created, changeA],
    ]

    for ordering in orderings {
        let store = try HouseholdStore()
        for envelope in ordering {
            try store.append([envelope])
        }
        let move = try store.move(id: moveId)
        #expect(move?.dateWindow?.earliestOn.day == 20, "order \(ordering.map(\.hlc)) produced \(String(describing: move?.dateWindow))")
        #expect(try store.eventCount() == all.count)
    }
}
