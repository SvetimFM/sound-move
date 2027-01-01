import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func envelope(
    id: UUID = UUID(),
    hlc: String,
    deviceId: UUID,
    moveId: UUID = UUID(),
) -> EventEnvelope {
    EventEnvelope(
        id: id,
        householdId: UUID(),
        streamType: .move,
        streamId: moveId,
        hlc: hlc,
        deviceId: deviceId,
        event: .moveDateWindowChanged(
            MoveDateWindowChanged(
                type: "move.date_window_changed",
                moveId: moveId,
                dateWindow: DateWindow(
                    earliestOn: CalendarDate(year: 2026, month: 11, day: 1),
                    latestOn: CalendarDate(year: 2026, month: 11, day: 1),
                    flexibility: .exact,
                ),
                reason: nil,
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
        proposalId: nil,
        causationId: UUID(),
        correlationId: UUID(),
        occurredAt: Date(),
        recordedAt: nil,
    )
}

@Test func ordersPrimarilyByHlc() {
    let deviceA = UUID()
    let earlier = envelope(hlc: "000000000001000:00000", deviceId: deviceA)
    let later = envelope(hlc: "000000000002000:00000", deviceId: deviceA)
    #expect(EventOrder.isOrderedBefore(earlier, later))
    #expect(!EventOrder.isOrderedBefore(later, earlier))
}

@Test func breaksHlcTiesByDeviceId() {
    let hlc = "000000000001000:00000"
    let lowDevice = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!
    let highDevice = UUID(uuidString: "ffffffff-ffff-4fff-bfff-ffffffffffff")!
    let fromLowDevice = envelope(hlc: hlc, deviceId: lowDevice)
    let fromHighDevice = envelope(hlc: hlc, deviceId: highDevice)
    #expect(EventOrder.isOrderedBefore(fromLowDevice, fromHighDevice))
}

@Test func breaksHlcAndDeviceTiesById() {
    let hlc = "000000000001000:00000"
    let device = UUID()
    let lowId = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!
    let highId = UUID(uuidString: "ffffffff-ffff-4fff-bfff-ffffffffffff")!
    let a = envelope(id: lowId, hlc: hlc, deviceId: device)
    let b = envelope(id: highId, hlc: hlc, deviceId: device)
    #expect(EventOrder.isOrderedBefore(a, b))
}

@Test func sortedProducesTheSameResultRegardlessOfInputOrder() {
    let deviceA = UUID()
    let deviceB = UUID()
    let e1 = envelope(hlc: "000000000001000:00000", deviceId: deviceA)
    let e2 = envelope(hlc: "000000000001000:00001", deviceId: deviceA)
    let e3 = envelope(hlc: "000000000002000:00000", deviceId: deviceB)

    let forward = EventOrder.sorted([e1, e2, e3])
    let backward = EventOrder.sorted([e3, e2, e1])
    let shuffled = EventOrder.sorted([e2, e3, e1])

    #expect(forward.map(\.id) == [e1.id, e2.id, e3.id])
    #expect(backward.map(\.id) == forward.map(\.id))
    #expect(shuffled.map(\.id) == forward.map(\.id))
}
