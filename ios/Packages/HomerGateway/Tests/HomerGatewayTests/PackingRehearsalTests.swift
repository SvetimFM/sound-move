#if DEBUG
import Foundation
import HomerContracts
import HomerData
import HomerDomain
import HomerGateway
import Testing

/// Exercise exactly the simulator seed against the real store, the
/// rehearsal gateway, local receipt validation and the editable plan.
@MainActor @Suite struct PackingRehearsalTests {
    @Test func chooseOneGroupThenPlanTheMoveWithoutSendingItsNames() async throws {
        let store = try HouseholdStore()
        let clock = HLCGenerator()
        let device = UUID()
        func command() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        try store.append(Commands.createHousehold(context: command()))
        let move = try SeattleDemo.seed(
            .packing, store: store, today: CalendarDate(year: 2027, month: 3, day: 4), context: command)
        let owner = try #require(try store.household()?.id)
        let board = try #require(try store.helperBoard(id: move, household: owner))
        #expect(board.rooms.count == 2 && board.items.count == 4 && board.plan?.packing == .shared)
        let item = try #require(board.items.first(where: { $0.label == "Blue bowls" }))
        let context = try store.onlineSettings()
        let session = PackingSession()
        var piece = PackingPreview(board, scope: .item(item))
        #expect(piece.role == nil && piece.request == nil)
        #expect(piece.window?.earliestOn.description == "2027-03-08")
        piece.choose(.responsibility(.household), on: board)
        guard case .advice(let reviewed) = piece.request else {
            Issue.record("Missing item request")
            return
        }
        #expect(
            reviewed.value.item.label == "Bowls" && reviewed.value.item.quantity == 6
                && reviewed.value.moveDateWindow == nil)
        let advice = try await session.ask(reviewed, store: store, settings: context, context: command) {
            permission, input in
            try await FakeGatewayClient(delay: .zero, permit: permission).packingGuidance(input)
        }
        #expect(advice.practice && advice.actions.count == 6)
        #expect(session.current(item: item, board: board, settings: context)?.id == advice.id)
        #expect(session.materials(board: board, settings: context).count == 1)
        let list = board.supplies(cached: session.materials(board: board, settings: context))
        let extra = try #require(list.first(where: { $0.source == .guidance }))
        #expect(extra.range?.lowCount == 2 && extra.range?.highCount == 4)
        let group = PackingPreview(board, scope: .boxes(room: nil))
        #expect(group.checkFirst.map(\.label) == ["Wallet"] && group.role == .mixed)
        guard case .boxes(let boxes) = group.request else {
            Issue.record("Missing box plan")
            return
        }
        #expect(boxes.count == 3 && boxes.groups.count == 2 && boxes.value.dateWindow == nil)
        let actual = String(decoding: try HomerJSON.encoder.encode(boxes.value), as: UTF8.self)
        for hidden in [
            "Blue", "Oak", "Wallet", "Example apartment", "206-555", "Building contact", "Living room", "Jo,",
        ] {
            #expect(!actual.contains(hidden))
        }
        let result = try await session.plan(boxes, store: store, settings: context, context: command) {
            permission, request in
            try await FakeGatewayClient(delay: .zero, permit: permission).planPacking(request)
        }
        let plan = result.suggestion.plan
        #expect(result.practice && plan.cartons.count == 3 && board.boxes.isEmpty)
        #expect(plan.cartons.allSatisfy { $0.proposedWeight != nil && $0.proposedReference != nil })
        try store.saveBoxPlan(plan, labels: BoxLabelPlan(board), approval: result, reviewed: true, context: command())
        let after = try #require(try store.helperBoard(id: move, household: owner))
        session.inventoryChanged(after, moveID: move)
        #expect(session.current(item: item, board: after, settings: context) == nil)
        #expect(session.materials(board: after, settings: context).isEmpty)
        #expect(after.needsPacking.map(\.label) == ["Wallet"] && after.observations.isEmpty)
        #expect(after.boxes.count == 3 && after.items == board.items)
        let records = try store.pendingEnvelopes().compactMap { entry -> TaskRunRecorded? in
            if case .taskRunRecorded(let report) = entry.event { return report }
            return nil
        }
        #expect(Set(records.map(\.runId)) == [reviewed.id, boxes.id])
        #expect(records.flatMap(\.attempts).allSatisfy { $0.adapter == "fake" && $0.costMicroUsd == 0 })
    }
}
#endif
