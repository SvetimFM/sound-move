#if DEBUG
import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import Testing
@testable import HomerData

@Suite struct BriefingStoreTests {
    let clock = HLCGenerator()
    let device = UUID()
    let today = CalendarDate(year: 2028, month: 2, day: 29)
    func command() -> CommandContext { .init(deviceId: device, hlcGenerator: clock, occurredAt: today.noon()) }

    @Test func freshlyEnteredMoveCanHandOffOneUndecidedCartonWithoutChangingTheMove() async throws {
        let store = try HouseholdStore()
        try store.append(Commands.createHousehold(context: command()))
        let move = try SeattleDemo.seed(.carton, store: store, today: today, context: command)
        let owner = try #require(try store.household()?.id)
        #expect(try store.helperBoard(id: move, household: UUID()) == nil)
        #expect(try store.helperBoard(id: move, household: nil) == nil)
        #expect(try store.helperBoard(id: UUID(), household: owner) == nil)
        let live = try #require(try store.helperBoard(id: move, household: owner))
        var state = BriefingReview(moveID: move)
        state.observe(live, household: owner)
        let list = try #require(state.source)
        let box = try #require(list.lines.first)
        #expect(box.needsDecision)
        #expect(box.localContents == ["6 × Blue mug"])
        #expect(!list.copy().shareable)
        state.choices.include(box, true)
        let pending = state.preview(check: try store.helperBoard(id: move, household: owner), household: owner)
        let printed = try #require(pending)
        let bytes = try await CrewHandoutPDF.prepare(printed.handout)
        let pdf = try #require(PDFDocument(data: bytes)?.string)
        #expect(pdf.contains("1. Box 8 · Fragile"))
        #expect(!pdf.contains("Blue mug"))
        #expect(printed.handout.tasks == 1)
        let after = try #require(try store.helperBoard(id: move, household: owner))
        #expect(live.entries == after.entries)
        #expect(live.items == after.items)
        #expect(live.boxes == after.boxes)
        #expect(after.items.first?.disposition == .undecided)
        let row = try after.record(.condition(box.id, .box, .withheld, detail: nil, capture: nil), context: command())
        try store.appendNative([row])
        let updated = try #require(try store.helperBoard(id: move, household: owner))
        let allowed = state.authorize(printed, check: updated, household: owner)
        #expect(!allowed)
        #expect(state.choices == CrewChoices())
        #expect(state.source?.exceptions.first?.reason == .withheld)
        #expect(state.source?.lines.isEmpty == true)
    }
}
#endif
