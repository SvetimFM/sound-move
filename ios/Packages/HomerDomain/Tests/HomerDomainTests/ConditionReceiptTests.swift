import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct ConditionReceiptTests {
    private let move = MoveProjection(
        id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: nil,
        captureIntent: nil)
    private let room = UUID(), item = UUID(), box = UUID(), picture = UUID()
    private let key = UUID(), device = UUID()
    private let at = Date(timeIntervalSince1970: 1_760_000_600)
    private let clock = HLCGenerator()
    private func command(_ id: UUID = UUID(), offset: TimeInterval = 0) -> CommandContext {
        .init(commandId: id, deviceId: device, hlcGenerator: clock, occurredAt: at.addingTimeInterval(offset))
    }

    private func board(
        _ events: [EventEnvelope] = [], source: CaptureAddedSource = .camera, imageTime: TimeInterval = 0,
        piece: UUID? = nil, include: Bool = true
    ) -> MoveBoard {
        let carton = BoxProjection(
            id: box, householdId: move.householdId, homeId: move.originHomeId, roomId: room, number: 3,
            contentsSummary: "Books", fragile: false, captureIds: [], itemIds: [piece ?? item])
        let photo = CaptureProjection(
            id: picture, householdId: move.householdId, homeId: move.originHomeId, roomId: room, moveId: move.id,
            mediaType: .jpeg, widthPx: 280, heightPx: 300, byteCount: 823, sha256: String(repeating: "1", count: 64),
            takenAt: at.addingTimeInterval(imageTime), custodyPoint: .delivery, source: source)
        return MoveBoard(move: move, boxes: [carton], captures: include ? [photo] : [], events: events)
    }
    private func review(_ board: MoveBoard) throws -> ConditionReview {
        try ConditionReview(#require(Reconciliation(board).lines.first), on: board)
    }
    @Test func transportAcknowledgementAndReorderingAreHarmlessButDeviceTimeAndSourcesMatter() throws {
        let arrival = try board().record(.stage(.delivery), context: command())
        func report(_ note: String = "White mark", offset: TimeInterval = 0) throws -> EventEnvelope {
            try board([arrival]).record(
                .condition(box, .box, .damaged, detail: note, capture: picture), context: command(key, offset: offset))
        }
        let first = try report()
        let old = try review(board([arrival, first]))
        let acknowledged = [first, arrival].map { $0.withRecordedAt(at.addingTimeInterval(900)) }
        let fresh = board(acknowledged)
        try old.check(on: fresh)
        let latest = try review(fresh)
        #expect(old.line != latest.line)
        #expect(latest.line.deliveryNote?.recordedAt == acknowledged.first?.recordedAt)
        let changed = try report("Blue mark")
        let later = try report(offset: 1)
        #expect(first.streamId == changed.streamId && changed.streamId == later.streamId)
        for revision in [
            board([arrival, changed]), board([arrival, later]), board(acknowledged, source: .photoLibrary),
            board(acknowledged, imageTime: 1), board(acknowledged, piece: UUID()), board(acknowledged, include: false),
        ] {
            #expect(throws: CountError.stale) { try old.check(on: revision) }
        }
    }

    @Test func aKnownStageNameCannotHideInterveningChanges() throws {
        let start = try board().record(.stage(.delivery), context: command())
        let reviewing = try review(board([start]))
        let close = try board([start]).record(.stage(.closed), context: command())
        let reopen = try board([start, close]).record(.stage(.delivery), context: command())
        let now = board([reopen, start, close])
        #expect(now.stage == reviewing.phase)
        #expect(throws: CountError.stale) { try reviewing.check(on: now) }
    }
}
