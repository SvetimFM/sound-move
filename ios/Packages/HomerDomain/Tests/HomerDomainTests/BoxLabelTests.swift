import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct BoxLabelTests {
    let move = MoveProjection(
        id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
        dateWindow: nil, captureIntent: nil)
    let room = UUID()
    private func command() -> CommandContext { .init(deviceId: UUID(), hlcGenerator: HLCGenerator()) }
    private func carton(_ n: Int, _ id: UUID = UUID(), _ note: String? = nil) -> BoxProjection {
        .init(
            id: id, householdId: move.householdId, homeId: move.originHomeId, roomId: room, number: n,
            contentsSummary: note, fragile: false, captureIds: [], itemIds: [])
    }
    private func board(_ boxes: [BoxProjection], name: String = "Kitchen") -> MoveBoard {
        let place = RoomProjection(
            id: room, householdId: move.householdId, homeId: move.originHomeId, name: name, kind: .kitchen)
        return MoveBoard(move: move, rooms: [place], boxes: boxes)
    }
    @Test func useEveryFreeLabelButNeverCommitAPartialOffer() {
        let edge = [carton(1), carton(3), carton(4), carton(9998), carton(4)]
        #expect(BoxManifest.numbers(edge, count: 4) == [9999, 2, 5, 6])
        #expect(BoxManifest.nextNumber(edge) == 9999)
        #expect(BoxManifest.nextNumber(edge + [carton(9999)]) == 2)
        #expect(BoxManifest.numbers([], count: 0) == [])
        #expect(BoxManifest.numbers([], count: 10000) == nil)
        #expect(BoxManifest.numbers([], count: -1) == nil)
        #expect(BoxManifest.numbers([], count: Int.max) == nil)
        let all = (1...9999).map { carton($0) }
        #expect(BoxManifest.nextNumber(all) == nil)
        var oneLeft = all
        oneLeft.remove(at: 345)
        #expect(BoxManifest.nextNumber(oneLeft) == 346)
        #expect(BoxManifest.numbers(oneLeft, count: 2) == nil)
    }

    @Test func onlyTheChosenPhysicalRecordMayChange() throws {
        let a = carton(7)
        let b = carton(7)
        let c = carton(7)
        let d = carton(7)
        let start = board([d, b, a, c])
        let sorted = start.boxes
        let ids = sorted.map(\.id)
        for (index, id) in ids.enumerated() {
            let draft = try BoxRelabel(on: start, boxID: id)
            #expect(draft.id == id && draft.original == 7 && draft.replacement == 8)
            #expect(draft.carton.location.ordinal == index + 1 && draft.carton.location.sameNumber == 4)
            #expect(throws: BoxLabelError.confirm) {
                try draft.correction(on: start, matched: false, context: command())
            }
            let allowed = board([c, d, b, a, carton(2)])
            let choice = try draft.correction(on: allowed, matched: true, context: command())
            guard case .boxCorrected(let change) = choice.event else {
                Issue.record("Expected one label correction")
                return
            }
            #expect(choice.streamId == id && change.boxId == id && change.field == .number)
            #expect(change.previousValue == "7" && change.value == "8")
            #expect(choice.actor.kind == .user && choice.proposalId == nil)
            for stale in [
                board([a, b, c]), board([a, b, c, d, carton(8)]), board([a, b, c, d, carton(7)]),
                board([a, b, c, d], name: "Study"), board([a, b, carton(7), d]),
            ] {
                #expect(throws: BoxLabelError.stale) {
                    try draft.correction(on: stale, matched: true, context: command())
                }
            }
        }
        #expect(throws: BoxLabelError.resolved) { try BoxRelabel(on: board([a]), boxID: a.id) }
        #expect(throws: BoxLabelError.stale) { try BoxRelabel(on: start, boxID: UUID()) }
    }

    @Test func avoidUnreviewedReceiptsAndRejectStaleManualChoice() throws {
        let picked = carton(7)
        let clash = carton(7)
        let a = board([picked])
        let b = board([picked, clash])
        func draft(_ input: MoveBoard) throws -> ConditionEdit {
            let row = try #require(Reconciliation(input).lines.first { $0.id == picked.id })
            var edit = ConditionEdit(ConditionReview(row, on: input))
            edit.select(.loaded)
            return edit
        }
        let first = try draft(a)
        #expect(first.review.quickAction == .loaded)
        #expect(throws: CountError.stale) { try first.events(on: b, context: command()) }
        var ambiguous = try draft(b)
        #expect(ambiguous.review.quickAction == nil)
        #expect(ambiguous.review.line.collision?.count == 2)
        #expect(throws: BoxLabelError.confirm) { try ambiguous.events(on: b, context: command()) }
        ambiguous.matchedCarton = true
        let checked = try ambiguous.events(on: b, context: command())
        #expect(checked.count == 2)
        #expect(throws: CountError.stale) { try ambiguous.events(on: a, context: command()) }
        let other = board([picked, carton(7)])
        #expect(throws: CountError.stale) { try ambiguous.events(on: other, context: command()) }
    }

    @Test func doNotMakeAnAccessCodePartOfTheCartonRecord() throws {
        for bad in ["Kitchen · gate code: 4521", "Gate code: ４５２１"] {
            #expect(throws: MoveInputError.access) {
                try BoxCommands.addBox(
                    householdId: move.householdId, homeId: move.originHomeId, roomId: room,
                    number: 2, contentsSummary: bad, fragile: false, captureIds: [], itemIds: [], context: command())
            }
            #expect(throws: MoveInputError.access) {
                try BoxCommands.correctBox(
                    householdId: move.householdId, boxId: UUID(), field: .contentsSummary,
                    value: bad, previousValue: nil, context: command())
            }
        }
        #expect(throws: BoxReviewError.summary) { try BoxCommands.checkSummary(String(repeating: "a", count: 501)) }
        try BoxCommands.checkSummary("Kitchen paper and tape")
    }
}
