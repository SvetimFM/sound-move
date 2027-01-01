import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct SeparateArrivalTests {
    private struct Trip {
        let move = MoveProjection(
            id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
            dateWindow: nil, captureIntent: nil)
        let device = UUID()
        let clock = HLCGenerator()
        let room = UUID()
        let camera = UUID()
        var quantity = 1
        var events = [EventEnvelope]()
        func command() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        var board: MoveBoard {
            let estimate = InventoryLine("Camera", quantity: quantity)
            let item = ItemProjection(
                id: camera, householdId: move.householdId, homeId: move.originHomeId,
                roomId: room, label: "Camera", category: .other, quantity: quantity, quantityIsEstimate: false,
                volumeRange: estimate.volume, weightRange: estimate.weight, dimensionRange: nil, fragile: true,
                disassemblyNotes: nil, disposition: .move)
            let place = RoomProjection(
                id: room, householdId: move.householdId, homeId: move.originHomeId,
                name: "Office", kind: .office)
            return .init(move: move, rooms: [place], items: [item], events: Array(events.reversed()) + events)
        }
        mutating func save(_ action: MoveAction) throws {
            events.append(try board.record(action, context: command()))
        }
        mutating func hold() throws {
            try save(.stage(.pickup))
            try save(.condition(camera, .item, .withheld, detail: "In our care", capture: nil))
            try save(.stage(.delivery))
        }

        func review(_ choice: SeparateChoice) throws -> SeparateReview {
            let b = board
            let line = try #require(Reconciliation(b).lines.first)
            var draft = SeparateReview(line, on: b)
            draft.choice = choice
            if draft.needsCount { draft.count = String(quantity) }
            draft.confirmed = true
            return draft
        }
        mutating func decide(_ choice: SeparateChoice) throws {
            let draft = try review(choice)
            let snapshot = board
            let event = try snapshot.record(.separate(draft), context: command())
            events.append(event)
            try draft.requireApplied(event, on: board)
            #expect(board.observations == snapshot.observations)
            #expect(board.charges == snapshot.charges)
            #expect(board.boxes == snapshot.boxes)
            #expect(board.issues == snapshot.issues)
        }
        mutating func raw(_ status: MoveConditionRecordedStatus) throws {
            var other = self
            other.events.removeAll()
            let command = MoveAction.condition(camera, .item, status, detail: "Earlier report", capture: nil)
            let entry = try other.board.record(command, context: self.command())
            events.append(entry)
        }
        mutating func run(_ steps: [String]) throws {
            try save(.stage(.delivery))
            for step in steps {
                switch step {
                case "hold": try save(.condition(camera, .item, .withheld, detail: nil, capture: nil))
                case "here", "apart", "shipment": try decide(SeparateChoice(rawValue: step))
                case "partial":
                    try save(
                        .condition(
                            camera, .item, .countedDelivery, detail: nil, capture: nil,
                            tally: .init(expected: quantity, present: 1, damaged: 1, missing: 1)))
                default:
                    if step.hasPrefix("old:") {
                        try raw(.init(rawValue: String(step.dropFirst(4))))
                    } else {
                        try save(.condition(camera, .item, .init(rawValue: step), detail: nil, capture: nil))
                    }
                }
            }
        }
        mutating func legacy(_ status: MoveConditionRecordedStatus) throws {
            let other = board
            try hold()
            events.append(
                try other.record(
                    .condition(camera, .item, status, detail: "Look again", capture: nil),
                    context: command()))
        }
    }

    @Test func noOrdinaryNoteOrDeliveryMovesTheCameraBackOntoTheTruck() throws {
        var trip = Trip()
        try trip.hold()
        let b = trip.board
        let cargo = Reconciliation(b)
        let line = try #require(cargo.lines.first)
        #expect(cargo.itemCount.total == 0 && cargo.itemCount.withheld == 1)
        #expect(b.settledRooms.isEmpty && b.incidents.isEmpty)
        let review = ConditionReview(line, on: b)
        for status: MoveConditionRecordedStatus in [.unchecked, .received, .missing, .damaged] {
            var edit = ConditionEdit(review)
            edit.select(status)
            #expect(throws: (any Error).self) { try edit.events(on: b, context: trip.command()) }
            #expect(throws: (any Error).self) {
                try b.record(.condition(trip.camera, .item, status, detail: nil, capture: nil), context: trip.command())
            }
        }
    }

    @Test func legacyConflictRemainsVisibleButCannotBecomeACarrierDemand() throws {
        var trip = Trip()
        try trip.legacy(.damaged)
        let b = trip.board
        let active = try #require(b.openIncidents.first)
        #expect(b.observations.map(\.value.status) == [.withheld, .damaged])
        #expect(active.title.contains("Received damaged") && active.title.contains("disagree"))
        #expect(throws: (any Error).self) { try ClaimDraft(board: b, incidentID: active.id) }
        #expect(LossReport.reports(b).first?.blocked == true)
        #expect(b.settledRooms.isEmpty)
    }

    private struct Scenario: Decodable {
        let name: String
        let quantity: Int
        let steps: [String]
        let total, loaded, received, damaged, missing, unchecked, held, personal, home, conflicts: Int
    }

    @Test func sameNineteenHistoriesAsTheGuide() throws {
        let cases = try VectorFixtures.decode([Scenario].self, fromVector: "separate-arrival.json")
        #expect(cases.count == 19)
        for c in cases {
            var trip = Trip()
            trip.quantity = c.quantity
            try trip.run(c.steps)
            let b = trip.board
            let cargo = Reconciliation(b)
            let count = cargo.itemCount
            let line = try #require(cargo.lines.first)
            let totals = [
                count.total, count.loaded, count.received, count.missing, count.damaged, count.unchecked,
                count.withheld, count.personal, count.separateConflicts,
            ]
            #expect(
                totals == [
                    c.total, c.loaded, c.received, c.missing, c.damaged, c.unchecked, c.held, c.personal, c.conflicts,
                ], "\(c.name)")
            #expect(line.confirmedAtHome == (c.home > 0), "\(c.name)")
            #expect(line.received == (c.received == c.quantity), "\(c.name)")
            let quantity = b.settledRooms.flatMap(\.items).reduce(0) { $0 + $1.quantity }
            #expect(quantity == c.home, "\(c.name)")
            #expect(b.separateRecords.count == c.steps.filter { ["here", "apart", "shipment"].contains($0) }.count)
            #expect(cargo.boxCount.total == 0)
        }
    }

    @Test func exactWholeCountsExplicitConfirmationAndOnlyCurrentOptions() throws {
        var trip = Trip()
        trip.quantity = 2
        try trip.hold()
        let board = trip.board
        let line = try #require(Reconciliation(board).lines.first)
        var draft = SeparateReview(line, on: board)
        #expect(draft.choice == nil && !draft.confirmed)
        #expect(draft.options == [.here, .shipment])
        draft.confirmed = true
        #expect(throws: SeparateError.choice) { try board.record(.separate(draft), context: trip.command()) }
        draft.choice = .here
        #expect(!draft.confirmed && draft.needsCount)
        for value in ["", "0", "1", "3", "-2", "+2", " 2", "2 ", "2.0", "1.5", "02", "２", "2x", "2\n"] {
            draft.count = value
            draft.confirmed = true
            #expect(throws: SeparateError.count(2)) { try board.record(.separate(draft), context: trip.command()) }
        }
        draft.count = "2"
        #expect(!draft.confirmed)
        #expect(throws: SeparateError.confirmation) { try board.record(.separate(draft), context: trip.command()) }
        draft.confirmed = true
        let event = try board.record(.separate(draft), context: trip.command())
        #expect(throws: SeparateError.timing) { try draft.requireApplied(event, on: board) }
        draft.choice = .shipment
        #expect(!draft.confirmed && !draft.needsCount)
        draft.choice = .apart
        draft.confirmed = true
        #expect(throws: SeparateError.choice) { try board.record(.separate(draft), context: trip.command()) }
        try trip.decide(.here)
        let again = try trip.review(.here)
        #expect(again.options == [.apart, .shipment])
        #expect(throws: SeparateError.choice) { try trip.save(.separate(again)) }
        try trip.decide(.apart)
        #expect(trip.board.observations.count == 1 && trip.board.settledRooms.isEmpty)
        try trip.save(.stage(.pickup))
        let early = try trip.review(.here)
        #expect(early.options == [.shipment])
        #expect(throws: SeparateError.choice) { try trip.save(.separate(early)) }
        try trip.decide(.shipment)
        let back = try #require(Reconciliation(trip.board).lines.first)
        #expect(back.restored && !back.loaded && !back.received && !back.confirmedAtHome)
        #expect(back.pickupText == "Pickup unconfirmed")
        #expect(back.pickupUnits == 0 && back.uncheckedUnits == 2)
    }

    @Test func twoOfflinePeopleSeeBothAnswersAndMissingAncestorsNeverCount() throws {
        var trip = Trip()
        try trip.hold()
        let before = trip.board
        let first = try trip.review(.here)
        let other = try trip.review(.shipment)
        let a = try before.record(.separate(first), context: trip.command())
        let b = try before.record(.separate(other), context: .init(deviceId: UUID(), hlcGenerator: trip.clock))
        trip.events += [b, a, b]
        let disputed = trip.board
        let line = try #require(Reconciliation(disputed).lines.first)
        #expect(line.separate.competing && line.separateConflict && !line.separate.incomplete)
        #expect(!line.personal && !line.restored && line.withheld)
        #expect(disputed.settledRooms.isEmpty)
        #expect(Set(line.separate.versions.map(\.id)) == [a.streamId, b.streamId])
        #expect(line.needsCheck(arrival: true))
        #expect(throws: (any Error).self) { try trip.save(.separate(first)) }
        #expect(throws: (any Error).self) {
            try trip.save(.condition(trip.camera, .item, .received, detail: nil, capture: nil))
        }
        try trip.decide(.here)
        let merged = trip.board
        #expect(Set(try #require(merged.separateRecords.last).value.previousIds) == [a.streamId, b.streamId])
        #expect(merged.settledRooms.first?.items.first?.id == trip.camera)
        #expect(merged.activity.filter { $0.title.contains("Brought home") }.count == 2)
        let complete = trip.events
        trip.events.removeAll { $0.id == a.id }
        let missing = try #require(Reconciliation(trip.board).lines.first)
        #expect(missing.separate.incomplete && missing.separateConflict && !missing.personal)
        let pending = try trip.review(.shipment)
        #expect(pending.options.isEmpty)
        #expect(throws: SeparateError.earlier) { try trip.save(.separate(pending)) }
        trip.events = Array(complete.reversed())
        #expect(trip.board.separateRecords == merged.separateRecords)
        let current = try #require(Reconciliation(merged).lines.first)
        #expect(current == Reconciliation(trip.board).lines.first)
        trip.quantity = 4
        let resized = try #require(Reconciliation(trip.board).lines.first)
        #expect(resized.separate.changedQuantity && !resized.personal && resized.withheld)
        #expect(trip.board.settledRooms.isEmpty)
        try trip.decide(.here)
        #expect(Reconciliation(trip.board).itemCount.personal == 4)
        #expect(trip.board.settledRooms.first?.pieces == 4)
    }

    @Test func aLaterStageOrCompetingDecisionStalesTheFormButAReceiptOrUnrelatedNoteDoesNot() throws {
        var trip = Trip()
        try trip.hold()
        let draft = try trip.review(.here)
        try trip.save(.journal(.note, "Extra blankets", capture: nil))
        trip.events = trip.events.map { $0.withRecordedAt(Date(timeIntervalSince1970: 100)) }
        try trip.save(.separate(draft))
        let prior = try trip.review(.apart)
        trip.events = trip.events.map { $0.withRecordedAt(Date(timeIntervalSince1970: 200)) }
        _ = try trip.board.record(.separate(prior), context: trip.command())
        try trip.save(.stage(.closed))
        try trip.save(.stage(.delivery))
        #expect(throws: CountError.stale) { try trip.save(.separate(prior)) }
        let review = try trip.review(.shipment)
        try trip.decide(.apart)
        #expect(throws: CountError.stale) { try trip.save(.separate(review)) }
        let changed = try trip.review(.here)
        trip.quantity = 2
        #expect(throws: CountError.stale) { try trip.save(.separate(changed)) }
    }

    @Test func aRoomCareAnInventoryAndNextMoveAllFollowTheSpecificConfirmation() throws {
        var h = SmallHousehold()
        let item = h.possession("Camera", later: false)
        let later = h.possession("Gloves")
        try h.record(.condition(item, .item, .withheld, detail: "Stayed with us", capture: nil))
        try h.record(.stage(.closed))
        func decide(_ b: MoveBoard, _ choice: SeparateChoice) throws -> MoveAction {
            let line = try #require(Reconciliation(b).lines.first { $0.id == item })
            var action = SeparateReview(line, on: b)
            action.choice = choice
            action.confirmed = true
            return .separate(action)
        }
        let original = h.board
        try h.record(decide(original, .here))
        let noRoom = try decide(h.board, .apart)
        try h.info(item, room: "Photo studio", care: h.today)
        #expect(throws: (any Error).self) { try h.record(noRoom) }
        let here = h.board
        let home = HomeScreenIndex(here, today: h.today)
        #expect(home.overview.total == 2 && home.overview.delivered == 0)
        #expect(home.overview.personal == 1 && home.overview.acquired == 1)
        #expect(home.search("Photo studio").rooms.first?.items.first?.id == item)
        #expect(home.search("PRIVATE-01").rooms.first?.items.first?.id == item)
        #expect(here.schedule(today: h.today).contains { $0.id.hasPrefix("care-") })
        let snapshot = try h.snapshot(item)
        #expect(snapshot.atHome && snapshot.personal && !snapshot.afterMove)
        var inventory = HomeInventoryDraft(here)
        inventory.selected = [item]
        inventory.purpose = .coverage
        let output = try inventory.copy(on: here, day: h.today)
        #expect(output.rows.count == 1)
        #expect(output.rows[0].personal && output.rows[0].receiptStatus == SeparateChoice.here.title)
        #expect(output.rows[0].details.isEmpty)
        for word in ["Gloves", "Photo studio", "PRIVATE-01", "Stayed with us", "1234.57", item.uuidString] {
            #expect(!String(describing: output).contains(word))
        }
        let next = NextMoveReview(here)
        #expect(next.lines.filter { $0.id == item && $0.personal && !$0.afterMove }.count == 1)
        #expect(next.lines.contains { $0.id == later && !$0.personal && $0.afterMove })
        var pick = NextMoveDraft(review: next)
        pick.selected = [item]
        let from = try MoveAddress.locality(city: "Seattle", state: "WA")
        let to = try MoveAddress.locality(city: "Kent", state: "WA")
        let copied = try pick.prepare(on: here, origin: from, destination: to, when: nil, context: h.context)
        let lines = copied.events.compactMap { row -> ItemAdded? in
            if case .itemAdded(let v) = row.event { return v }
            return nil
        }
        #expect(lines.count == 1 && lines.first?.label == "Camera")
        #expect(lines.first?.itemId != item)
        #expect(!String(describing: copied.events).contains("PRIVATE-01"))
        let withdraw = try decide(here, .apart)
        try h.record(withdraw)
        let apart = h.board
        let view = HomeScreenIndex(apart, today: h.today)
        #expect(view.overview.personal == 0 && view.overview.total == 1)
        #expect(view.overview.privateReviews.map(\.id) == [item])
        #expect(view.search("Photo studio").rooms.isEmpty)
        #expect(view.search("PRIVATE-01").rooms.isEmpty)
        #expect(!apart.schedule(today: h.today).contains { $0.id.hasPrefix("care-") })
        #expect(!snapshot.matches(apart))
        #expect(throws: InventoryCopyError.changed) { try inventory.copy(on: apart, day: h.today) }
        #expect(throws: NextMoveError.stale) {
            try pick.prepare(on: apart, origin: from, destination: to, when: nil, context: h.context)
        }
        #expect(NextMoveReview(apart).lines.map(\.id) == [later])
        let again = try decide(apart, .here)
        try h.record(again)
        #expect(h.board.schedule(today: h.today).contains { $0.id.hasPrefix("care-") })
        #expect(!inventory.source.matches(h.board) && !snapshot.matches(h.board))
        #expect(NextMoveReview(h.board) != next)
    }

    @Test func erasingThePickupCoversAllItsDecisionsIncludingLateOnes() throws {
        var trip = Trip()
        try trip.hold()
        let original = trip.board
        let late = try original.record(.separate(trip.review(.shipment)), context: trip.command())
        try trip.decide(.here)
        try trip.decide(.apart)
        try trip.decide(.here)
        let board = trip.board
        let pickup = try #require(board.observations.first)
        let history = try #require(board.separateRecords.last)
        #expect(throws: SeparateError.review) { try board.record(.delete(history.id), context: trip.command()) }
        let erased = try board.batch(.delete(pickup.id), context: trip.command(), custody: trip.command())
        #expect(Set(erased.map(\.streamId)) == Set(board.separateRecords.map(\.id) + [pickup.id]))
        #expect(late.privacyParents.contains { $0.type == .item && $0.id == trip.camera })
        #expect(late.privacyParents.contains { $0.type == .moveEntry && $0.id == pickup.id })
        let tombstone = try late.removingChild(of: erased[0])
        #expect(tombstone.streamId == late.streamId)
        trip.events += [erased[0], late]
        #expect(trip.board.separateRecords.isEmpty)
        #expect(!trip.board.activity.contains { $0.title.contains("Brought home") })
        trip.events += erased + [tombstone, late]
        #expect(trip.board.observations.isEmpty && trip.board.separateRecords.isEmpty)
        #expect(trip.board.settledRooms.isEmpty)
        #expect(Reconciliation(trip.board).itemCount.total == 1)
    }

    @Test func returningToTheShipmentPreservesTheRealEvidenceWithoutAnAssumedPickup() throws {
        var trip = Trip()
        try trip.legacy(.missing)
        let disputed = trip.board
        let issue = try #require(disputed.openIncidents.first)
        let restore = try trip.review(.shipment)
        #expect(restore.options == [.shipment] && restore.total == 1 && restore.newTotal == 1)
        #expect(throws: SeparateError.review) { try ClaimReview(board: disputed, incidentID: issue.id) }
        try trip.save(.issue(issue.id, .submitted, remedy: "Trace shipment", amount: nil))
        #expect(throws: CountError.stale) { try trip.save(.separate(restore)) }
        let earlier = trip.board
        try trip.decide(.shipment)
        let after = trip.board
        #expect(after.issues[issue.id]?.value.state == .submitted)
        #expect(after.observations == earlier.observations)
        #expect(after.incidents.first?.id == issue.id)
        #expect(after.settledRooms.isEmpty && Reconciliation(after).itemCount.missing == 1)
        try trip.save(.issue(issue.id, .open, remedy: "Trace shipment", amount: nil))
        let restored = trip.board
        let inquiry = try ClaimDraft(board: restored, incidentID: issue.id, includeNotes: true)
        #expect(inquiry.text.contains("Please confirm pickup"))
        #expect(inquiry.text.contains("Look again"))
        #expect(!inquiry.text.contains("In our care"))
        #expect(inquiry.missingEvidence.contains("Check pickup evidence for this piece"))
        #expect(LossReport.reports(restored).first?.blocked == false)
        #expect(LossBasis(restored) != LossBasis(disputed))
    }

    @Test func checkACartonWithARepeatedLabelWithoutAReceiptForAnItemSharingItsID() throws {
        let trip = Trip()
        let second = UUID()
        var entries = [EventEnvelope]()
        func board(_ handoffs: [BoxCustodyPoint: BoxCustodyRecord] = [:], withItem: Bool = true) -> MoveBoard {
            let b = trip.board
            let cartons = [trip.camera, second].map { id in
                BoxProjection(
                    id: id, householdId: b.move.householdId, homeId: b.move.originHomeId, roomId: trip.room,
                    number: 7, contentsSummary: id == second ? "Records" : "Camera", fragile: false, captureIds: [],
                    itemIds: id == second || !withItem ? [] : [trip.camera],
                    custodyByPoint: id == second ? [:] : handoffs)
            }
            return .init(
                move: b.move, rooms: b.rooms, items: b.items, boxes: cartons, events: entries + entries.reversed())
        }
        func box(_ b: MoveBoard) throws -> LoadLine {
            try #require(Reconciliation(b).lines.first { $0.subject == .box && $0.id == trip.camera })
        }
        entries.append(
            try board().record(
                .condition(trip.camera, .box, .withheld, detail: nil, capture: nil), context: trip.command()))
        entries.append(try board().record(.stage(.delivery), context: trip.command()))
        let before = board()
        var check = try SeparateReview(box(before), on: before)
        #expect(check.line.collision != nil)
        check.choice = .here
        check.confirmed = true
        #expect(throws: BoxLabelError.confirm) { try before.record(.separate(check), context: trip.command()) }
        check.matchedCarton = true
        #expect(!check.confirmed)
        check.confirmed = true
        #expect(throws: CountError.stale) {
            try board(withItem: false).record(.separate(check), context: trip.command())
        }
        let changes = try before.batch(.separate(check), context: trip.command(), custody: trip.command())
        #expect(changes.count == 1)
        entries += changes
        let after = board()
        try check.requireApplied(changes[0], on: after)
        #expect(after.boxes.allSatisfy { $0.custodyByPoint.isEmpty })
        let cargo = Reconciliation(after)
        #expect(cargo.itemCount.unchecked == 1 && cargo.itemCount.personal == 0)
        #expect(cargo.boxCount.total == 1 && cargo.boxCount.personal == 1)
        #expect(after.settledRooms.flatMap(\.boxes).map(\.id) == [trip.camera])
        #expect(after.settledRooms.flatMap(\.items).isEmpty)
        #expect(BoxHandoffIndex(after)[trip.camera]?.problem(at: .opened) == .held)
        #expect(try BoxInspection(after, boxID: trip.camera).eligible.isEmpty)
        let snapshot = HomeOverview(after, today: .init(year: 2028, month: 1, day: 1))
        #expect(snapshot.total == 0 && snapshot.personalBoxes == 1)
        let custody = BoxCustodyRecord(occurredAt: .distantFuture, who: .me)
        for point: BoxCustodyPoint in [.loaded, .unloaded, .delivered, .opened] {
            let crossed = board([point: custody])
            let mixed = try box(crossed)
            #expect(mixed.separateConflict && !mixed.personal && !mixed.confirmedAtHome)
            #expect(crossed.settledRooms.isEmpty)
            #expect(SeparateReview(mixed, on: crossed).options == [.shipment])
            #expect(Reconciliation(crossed).needsReceiptReview)
        }
    }

    @Test func oneProjectionForALargeHouseholdKeepsHomeAndShipmentUnitsDisjoint() throws {
        let trip = Trip()
        let original = trip.board
        let model = try #require(original.items.first)
        var items = [ItemProjection]()
        var entries = [EventEnvelope]()
        for i in 1...1000 {
            let id = UUID()
            items.append(
                .init(
                    id: id, householdId: original.move.householdId, homeId: original.move.originHomeId,
                    roomId: trip.room, label: "Camera \(i)", category: .other, quantity: 1, quantityIsEstimate: false,
                    volumeRange: model.volumeRange, weightRange: model.weightRange, dimensionRange: nil, fragile: false,
                    disassemblyNotes: nil, disposition: .move))
            let condition = MoveConditionRecorded(
                type: "move.condition_recorded", moveId: trip.move.id, subjectId: id,
                subject: .item, status: .withheld, captureId: nil, detail: nil, offerId: nil, tally: nil)
            let pickup = try original.privateEntry(.moveConditionRecorded(condition), context: trip.command())
            entries.append(pickup)
            if i % 2 == 0 {
                let choice = MoveSeparateRecorded(
                    type: "move.separate_recorded", moveId: trip.move.id, subject: .item,
                    subjectId: id, pickupId: pickup.streamId, expected: 1, choice: .here, previousIds: [])
                entries.append(try original.privateEntry(.moveSeparateRecorded(choice), context: trip.command()))
            }
        }
        entries.append(try original.record(.stage(.delivery), context: trip.command()))
        let b = MoveBoard(
            move: original.move, rooms: original.rooms, items: items, events: entries.reversed() + entries)
        let screen = HomeScreenIndex(b, today: .init(year: 2028, month: 1, day: 1))
        #expect(screen.cargo.lines.count == 1000)
        #expect(screen.cargo.itemCount.total == 0 && screen.cargo.itemCount.withheld == 1000)
        #expect(screen.overview.total == 500 && screen.overview.delivered == 0)
        #expect(screen.overview.personal == 500 && screen.overview.boxes == 0)
        #expect(screen.directory.rooms.flatMap(\.items).count == 500)
        #expect(screen.search("Camera 998").rooms.first?.items.count == 1)
        let index = UnpackingIndex(b)
        #expect(index.initialFilter(for: "Camera 998") == .separate)
        #expect(index.find("Camera 998").hasHiddenSeparate && !index.find("Other").hasHiddenSeparate)
        #expect(index.find(filter: .separate).rows.count == 1000)
        let personal = try #require(index.find("Camera 998", filter: .separate).rows.first)
        #expect(personal.personal && personal.reviewSeparate)
        let action = try index.separateReview(personal, on: b)
        #expect(action.options == [.apart, .shipment])
        #expect(throws: (any Error).self) { try index.review(personal, on: b) }
    }

}
