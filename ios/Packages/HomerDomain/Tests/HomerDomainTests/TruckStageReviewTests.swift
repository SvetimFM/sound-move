import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct TruckStageReviewTests {
    let clock = HLCGenerator()
    let device = UUID()
    private let move = MoveProjection(
        id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: nil,
        captureIntent: nil)
    private func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }

    @Test(arguments: MoveStageChangedStage.allKnown)
    func oneCommandPerRequestEvenAcrossNewContexts(stage: MoveStageChangedStage) throws {
        let empty = MoveBoard(move: move)
        let initial = try empty.record(.stage(stage), context: context())
        let b = MoveBoard(move: move, events: [initial])
        let review = try TruckStageReview(b)
        #expect(review.summary == "No belongings on this list.")
        #expect(review.from == stage && review.to == stage.next)
        #expect(review.asksBeforeSaving == [.pickup, .delivery].contains(stage))
        #expect(review.openReports == 0 && review.remainingLines == 0)
        #expect(!review.effect.isEmpty && !review.action.isEmpty)
        let a = try review.event(on: b, context: context())
        let again = try review.event(on: b, context: context())
        #expect(a.streamId == again.streamId && a.event == again.event && a.id == again.id)
        let changed = MoveBoard(move: move, events: [a, initial])
        #expect(changed.stage == stage.next && changed.phases.count == 2)
        #expect(throws: TruckStageError.changed) { try review.event(on: changed, context: context()) }
        if [.planning, .pickup].contains(stage) {
            let direct = try TruckStageReview(b, alreadyAtDelivery: true)
            #expect(direct.asksBeforeSaving && direct.to == .delivery && direct.from == stage)
            #expect(direct.id != review.id && direct.effect.contains("earlier notes"))
        } else {
            #expect(throws: TruckStageError.changed) { try TruckStageReview(b, alreadyAtDelivery: true) }
        }
    }

    @Test func activeMoveAndContentsMatterEvenWhenAllLabelsAndTotalsAreIdentical() throws {
        let room = UUID()
        let cartonID = UUID()
        func board(_ piece: UUID, _ m: MoveProjection) -> MoveBoard {
            let carton = BoxProjection(
                id: cartonID, householdId: m.householdId, homeId: m.originHomeId, roomId: room, number: 5,
                contentsSummary: nil, fragile: false, captureIds: [], itemIds: [piece])
            return MoveBoard(move: m, boxes: [carton])
        }
        let id = UUID()
        let s = try TruckStageReview(board(id, move))
        let other = MoveProjection(
            id: UUID(), householdId: move.householdId, originHomeId: move.originHomeId,
            destinationHomeId: move.destinationHomeId, dateWindow: nil, captureIntent: nil)
        for latest in [board(UUID(), move), board(id, other)] {
            #expect(try TruckStageReview(latest).summary == s.summary)
            #expect(throws: TruckStageError.changed) { try s.event(on: latest, context: context()) }
        }
    }
}
