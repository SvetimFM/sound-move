import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct TruckStageStoreTests {
    private let price = Money(amountCents: 240000, currency: "USD")

    @discardableResult
    private func box(_ h: SeattleTestMove, _ item: UUID) throws -> UUID {
        let carton = try BoxCommands.addBox(
            householdId: h.householdID, homeId: h.board.move.originHomeId,
            roomId: h.roomID, number: 7, contentsSummary: "Private carton", fragile: true, captureIds: [],
            itemIds: [item], context: h.command())
        try h.store.append([carton.envelope])
        return carton.boxId
    }

    @discardableResult
    private func save(_ h: SeattleTestMove, _ review: TruckStageReview) throws -> UUID {
        let result = try h.store.saveTruckStage(review, context: h.command())
        let b = try h.board
        #expect(b.phases.last?.id == result && b.stage == review.to)
        return result
    }

    private func reject(_ h: SeattleTestMove, _ review: TruckStageReview) throws {
        let before = try h.store.allEnvelopes(householdId: h.householdID)
        #expect(throws: TruckStageError.changed) { try h.store.saveTruckStage(review, context: h.command()) }
        #expect(try h.store.allEnvelopes(householdId: h.householdID) == before)
    }

    @Test func oneTransitionAtATimePreservesMixedCountsIssuesAndThePickupSnapshot() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("6 x Chair\nLamp\nRug")
        let items = try h.board.items
        let chairs = try #require(items.first { $0.quantity == 6 })
        let lamp = try #require(items.first { $0.label == "Lamp" })
        let rug = try #require(items.first { $0.label == "Rug" })
        let carton = try box(h, lamp.id)
        let start = try TruckStageReview(h.board)
        #expect(start.from == .planning && start.to == .pickup && !start.asksBeforeSaving)
        try save(h, start)
        try reject(h, start)
        let manifest = try #require(try h.board.phases.first?.value)
        #expect(Set(manifest.itemIds) == Set(items.map(\.id)) && manifest.boxIds == [carton])
        try h.act(.condition(rug.id, .item, .withheld, detail: nil, capture: nil))
        try h.act(
            .condition(
                chairs.id, .item, .countedPickup, detail: nil, capture: nil,
                tally: .init(expected: 6, present: 5, damaged: 0, missing: 0)))
        try h.act(.condition(carton, .box, .loaded, detail: nil, capture: nil))
        let finish = try TruckStageReview(h.board)
        #expect(finish.asksBeforeSaving && finish.to == .transit && finish.remainingLines == 2)
        #expect(finish.summary.contains("5 of 7 loaded · 1 off the load"))
        #expect(finish.summary.contains("Boxes · 1 of 1 loaded"))
        try save(h, finish)
        let arrival = try TruckStageReview(h.board)
        #expect(!arrival.asksBeforeSaving && arrival.to == .delivery)
        try save(h, arrival)
        try h.act(
            .condition(
                chairs.id, .item, .countedDelivery, detail: nil, capture: nil,
                tally: .init(expected: 6, present: 3, damaged: 1, missing: 2)))
        try h.act(.condition(carton, .box, .received, detail: nil, capture: nil))
        try h.act(.money(.extraRequested, price, reason: "A new charge"))
        let before = try h.board
        let closed = try TruckStageReview(before)
        #expect(closed.asksBeforeSaving && closed.openReports == 2 && closed.remainingLines == 2)
        #expect(closed.summary.contains("3 of 7 received · 2 unchecked · 2 missing · 1 damaged"))
        #expect(closed.summary.contains("Boxes · 1 of 1 received"))
        try save(h, closed)
        let after = try h.board
        #expect(after.stage == .closed && after.observations == before.observations)
        #expect(after.charges == before.charges && after.issues == before.issues)
        let reopen = try TruckStageReview(after)
        #expect(reopen.to == .delivery && !reopen.asksBeforeSaving)
        try save(h, reopen)
        try reject(h, closed)
        #expect(try h.board.phases.count == 5)
        let mirror = try HouseholdStore()
        let events = try h.store.allEnvelopes(householdId: h.householdID)
        try mirror.append(Array(events.reversed()))
        try mirror.append(events)
        let copy = try #require(try mirror.moveBoard(id: h.moveID))
        #expect(copy.stage == .delivery && copy.phases.count == 5)
        #expect(try TruckStageReview(copy).summary == closed.summary)
    }

    @Test func twoPhonesSwapCheckedPiecesWithIdenticalTotals() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Lamp\nDesk")
        try h.act(.stage(.delivery))
        let items = try h.board.items
        try h.act(.condition(items[0].id, .item, .received, detail: nil, capture: nil))
        let first = try h.board
        let close = try TruckStageReview(first)
        let partner = try HouseholdStore()
        try partner.append(h.store.allEnvelopes(householdId: h.householdID))
        let clock = HLCGenerator()
        let phone = UUID()
        func other() -> CommandContext { .init(deviceId: phone, hlcGenerator: clock) }
        let changed = try #require(try partner.moveBoard(id: h.moveID))
        let left = try changed.record(
            .condition(items[0].id, .item, .unchecked, detail: nil, capture: nil), context: other())
        let right = try changed.record(
            .condition(items[1].id, .item, .received, detail: nil, capture: nil), context: other())
        try partner.append([left, right])
        try h.store.append([right, left, right])
        let now = try TruckStageReview(h.board)
        #expect(now.remainingLines == 1 && now.summary == close.summary)
        #expect(try Reconciliation(h.board).lines.first(where: { $0.received })?.id == items[1].id)
        try reject(h, close)
        try save(h, now)
    }
}

extension TruckStageStoreTests {
    @Test(arguments: ["planning", "pickup"])
    func joiningAtDeliveryDoesNotInventAnEarlierCheck(_ phase: String) throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Table lamp")
        if phase == "pickup" { try h.act(.stage(.pickup)) }
        let b = try h.board
        let go = try TruckStageReview(b, alreadyAtDelivery: true)
        #expect(go.skipsPickup && go.asksBeforeSaving && go.from == b.stage)
        #expect(go.to == .delivery && go.remainingLines == 1 && go.action == "Start delivery")
        #expect(try h.board.phases == b.phases)
        try save(h, go)
        let now = try h.board
        #expect(now.phases.count == b.phases.count + 1 && now.phases.last?.value.itemIds.isEmpty == true)
        #expect(now.observations.isEmpty && now.stage == .delivery)
        #expect(Reconciliation(now).loaded == 0 && Reconciliation(now).unchecked == 1)
        #expect(throws: TruckStageError.changed) { try TruckStageReview(now, alreadyAtDelivery: true) }
    }

    @Test(arguments: [
        "add", "remove", "quantity", "reassign", "route", "disposition", "report", "photo", "offer", "stage", "return",
        "note",
    ])
    func aNewReviewIsRequiredEvenForMatchingTotals(_ update: String) throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Table lamp\nDresser")
        let item = try #require(try h.board.items.first)
        let carton = try box(h, item.id)
        let claim = try h.act(.money(.extraRequested, price, reason: "Additional charge"))
        if update == "report" { try h.act(.issue(claim, .resolved, remedy: nil, amount: nil)) }
        func offer(_ name: String) throws {
            let terms = MoveTerms(
                vendor: name, role: .carrier, carrier: nil, identifier: nil, quoteType: .nonbinding, total: price,
                deposit: nil, pickup: nil, delivery: nil, valuation: .unknown, cancellationOn: nil, terms: nil,
                written: true,
                surveyed: true, cashOnly: false, blankFields: false)
            let id = try h.act(.offer(terms, kind: .agreed, baseline: nil, document: nil))
            try h.act(.plan(.professional, .household, .cost, offer: id))
        }
        if update == "offer" { try offer("First carrier") }
        if update == "note" { try h.act(.condition(item.id, .item, .loaded, detail: "Already loaded", capture: nil)) }
        try h.act(.stage(.pickup))
        let b = try h.board
        let first = try TruckStageReview(b)
        let skip = try TruckStageReview(b, alreadyAtDelivery: true)
        switch update {
        case "add": try h.add("Painting")
        case "remove":
            try h.store.append(
                ItemCommands.deleteItem(householdId: h.householdID, itemId: item.id, context: h.command()))
        case "quantity":
            var draft = InventoryCorrection(item)
            draft.basis = .estimate
            draft.quantity = 4
            try h.store.updateItem(item, with: draft.review(in: b, context: h.command()))
        case "reassign":
            let event = try Commands.addRoom(
                householdId: h.householdID, homeId: b.move.originHomeId, name: "Hall", kind: .other,
                context: h.command())
            guard case .roomAdded(let room) = event[0].event else { throw MoveInputError.invalid }
            try h.store.append(event)
            try h.store.append([
                BoxCommands.correctBox(
                    householdId: h.householdID, boxId: carton, field: .roomId, value: room.roomId.uuidString,
                    previousValue: h.roomID.uuidString, knownRoomIds: [h.roomID, room.roomId], context: h.command())
            ])
        case "route":
            let old = try #require(b.destination)
            let stop = try MoveAddress.locality(city: "Redmond", state: "WA")
            try h.store.append([Commands.setAddress(for: old, address: stop, context: h.command())])
        case "disposition":
            try h.store.append([
                ItemCommands.setDisposition(
                    householdId: h.householdID, itemId: item.id, disposition: .donate, context: h.command())
            ])
        case "report": try h.act(.issue(claim, .open, remedy: nil, amount: nil))
        case "photo":
            let id = try h.capture(Data([0, 22, 8]), point: .pickup)
            try h.act(.condition(item.id, .item, .beforeLoading, detail: nil, capture: id))
        case "offer": try offer("Another carrier")
        case "stage": try h.act(.stage(.delivery))
        case "return":
            try h.act(.stage(.transit))
            try h.act(.stage(.pickup))
        default: try h.act(.condition(item.id, .item, .loaded, detail: "Changed the note", capture: nil))
        }
        try reject(h, first)
        try reject(h, skip)
    }

    @Test func acknowledgementAndJournalAreIndependentAndALateRetryCannotReviveAnErasedStage() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("stage.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        try h.add("Lamp")
        try h.act(.stage(.delivery))
        let item = try #require(try h.board.items.first)
        try h.act(.condition(item.id, .item, .received, detail: nil, capture: nil))
        let close = try TruckStageReview(h.board)
        let reopened = try HouseholdStore(path: path)
        let events = try reopened.pendingEnvelopes()
        let received = Date(timeIntervalSince1970: 1_900_000_887)
        try reopened.append(events.reversed().map { $0.withRecordedAt(received) })
        try h.act(.journal(.paperwork, "File copy", capture: nil))
        #expect(try h.board.observations.first?.recordedAt == received)
        let id = try reopened.saveTruckStage(close, context: h.command())
        #expect(try h.board.stage == .closed)
        try h.act(.delete(id))
        #expect(try h.board.stage == .delivery)
        #expect(throws: (any Error).self) { try reopened.saveTruckStage(close, context: h.command()) }
        #expect(try h.board.stage == .delivery)
        let retired = try TruckStageReview(h.board)
        let next = try save(h, retired)
        #expect(next != id)
    }

    @Test func olderClockWrongHouseholdAndErasedMoveCannotProduceAReceipt() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.act(.stage(.delivery))
        let review = try TruckStageReview(h.board)
        let other = try SeattleTestMove(HouseholdStore())
        #expect(throws: MoveInputError.reference) { try other.store.saveTruckStage(review, context: other.command()) }
        let count = try h.store.pendingEnvelopes().count
        let old = CommandContext(deviceId: UUID(), hlc: .init(millis: 1_600_000_000_000, counter: 4))
        #expect(throws: MoveInputError.reference) { try h.store.saveTruckStage(review, context: old) }
        #expect(try h.board.stage == .delivery)
        #expect(try h.store.pendingEnvelopes().count == count)
        try h.store.removeMove(h.store.reviewMoveRemoval(h.moveID, in: h.householdID), context: h.command())
        #expect(throws: MoveInputError.reference) { try h.store.saveTruckStage(review, context: h.command()) }
        #expect(try h.store.moveBoard(id: h.moveID) == nil)
    }
}
