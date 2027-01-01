import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

private func locality(_ city: String = "", _ region: String = "") throws -> Address {
    try MoveAddress.locality(city: city, state: region)
}

private extension SeattleTestMove {
    func homeCard(_ id: UUID, _ name: String) throws {
        try act(.homeItem(.init(type: "move.home_item_recorded", moveId: moveID, itemId: id, roomLabel: name,
            manufacturer: "Private manufacturer", model: "Private model", serial: "Private serial",
            purchasedOn: nil, paid: .init(amountCents: 85400, currency: "USD"), receipt: "Private filing cabinet",
            warrantyEndsOn: nil, careOn: nil, careNote: "Private maintenance")))
    }

    func begin(_ review: NextMoveStart, context: CommandContext? = nil) throws -> UUID {
        try store.openNextMove(review, origin: review.draft.review.startingCity ?? locality(),
                               destination: locality(), when: nil, context: context ?? command())
    }
}

@Suite struct SeattleNextMoveTests {
    @Test func onlySelectedReceivedLinesMoveAndNoPrivateOrPackingHistoryIsInherited() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Lamp\nPlate\nRug\nSofa\nVacuum\nVase\nWatch\nRadio")
        let board = try h.board
        func id(_ label: String) throws -> UUID {
            guard let item = board.items.first(where: { $0.label == label }) else { throw MoveInputError.reference }
            return item.id
        }
        let lamp = try id("Lamp"), plate = try id("Plate"), rug = try id("Rug"), sofa = try id("Sofa")
        let vacuum = try id("Vacuum"), vase = try id("Vase"), watch = try id("Watch"), radio = try id("Radio")
        let old = try #require(board.items.first { $0.id == lamp })
        var edit = InventoryCorrection(old)
        edit.highValue = true
        edit.fragile = true
        try h.store.updateItem(old, with: edit.review(in: board, context: h.command()))
        let corrections = [
            try ItemCommands.correctItem(householdId: h.householdID, itemId: lamp, field: .disassemblyNotes,
                value: "Private packing", previousValue: nil, context: h.command()),
            try ItemCommands.setDisposition(householdId: h.householdID, itemId: sofa, disposition: .donate, context: h.command())
        ]
        try h.store.append(corrections)
        let box = try BoxCommands.addBox(householdId: h.householdID, homeId: old.homeId, roomId: old.roomId, number: 9,
            contentsSummary: "Private label", fragile: true, captureIds: [], itemIds: [plate, lamp], context: h.command())
        try h.store.append([box.envelope])
        let terms = try OfferReading(pasted: "Company: Private Mover\nTotal: $854.00\nPickup: 2027-04-24")
        let price = try h.act(.offer(terms.terms, kind: .estimate, baseline: nil, document: nil))
        try h.act(.plan(.professional, .household, .cost, offer: price))
        try h.act(.money(.extraRequested, .init(amountCents: 240000, currency: "USD"), reason: "Private demand"))
        try h.act(.stage(.pickup))
        try h.act(.task(MoveBoard.packedKey(rug), done: true))
        try h.act(.stage(.delivery))
        try h.act(.condition(box.boxId, .box, .received, detail: nil, capture: nil))
        let image = try h.capture(Data([0, 83, 3]), point: .delivery)
        try h.act(.condition(lamp, .item, .received, detail: "Private report", capture: image))
        try h.homeCard(lamp, "Study")
        try h.act(.condition(rug, .item, .received, detail: nil, capture: nil))
        try h.homeCard(rug, "Study")
        try h.act(.condition(vacuum, .item, .missing, detail: nil, capture: nil))
        let damaged = try h.act(.condition(vase, .item, .damaged, detail: nil, capture: nil))
        let restored = try h.act(.condition(watch, .item, .damaged, detail: nil, capture: nil))
        try h.act(.issue(restored, .resolved, remedy: "Private repair", amount: nil))
        try h.act(.issue(damaged, .submitted, remedy: nil, amount: nil))
        try h.act(.condition(radio, .item, .received, detail: nil, capture: nil))
        try h.act(.stage(.closed))

        var user = try h.store.reviewNextMove(from: h.moveID)
        let review = user.draft.review
        #expect(review.startingCity == (try locality("Bellevue", "WA")))
        #expect(review.leftOut == [.missing: 1, .unconfirmed: 1, .damaged: 1, .setAside: 1])
        #expect(review.boxes == 1 && review.rooms.count == 2)
        #expect(Set(review.lines.map(\.id)) == [lamp, rug, watch, radio])
        #expect(!user.ready)
        #expect(throws: NextMoveError.choose) { try h.begin(user) }
        let study = try #require(review.rooms.first { $0.label == "Study" })
        user.draft.include(study, all: true)
        #expect(user.draft.selected == [lamp, rug] && user.draft.groupCount == 1)
        user.draft.include(study, all: false)
        #expect(user.draft.selected.isEmpty)
        for group in review.rooms { user.draft.include(group, all: true) }
        #expect(!user.draft.selected.contains(watch))
        user.draft.selected.insert(watch)
        #expect(throws: NextMoveError.damaged) { try h.begin(user) }
        user.draft.checkedDamage.insert(watch)
        user.draft.selected.remove(radio)
        user.draft.selected.insert(plate)
        #expect(throws: NextMoveError.choose) { try h.begin(user) }
        user.draft.selected.remove(plate)
        user.draft.names[study.id] = "Door code 1234"
        #expect(throws: NextMoveError.room) { try h.begin(user) }
        user.draft.names[study.id] = "Library"
        user.draft.kinds[study.id] = .office
        #expect(user.ready && user.draft.groupCount == 2 && user.draft.pieces == 3)

        let command = h.command()
        let start = try h.begin(user, context: command)
        let next = try #require(try h.store.moveBoard(id: start))
        #expect(next.origin?.address == review.startingCity)
        #expect(next.destination?.address == (try locality()))
        #expect(next.move.originHomeId != board.move.destinationHomeId)
        #expect(next.pickup == nil && next.stage == .planning && next.route == .unknown)
        #expect(next.offers.isEmpty && next.charges.isEmpty && next.reservations.isEmpty && next.plan == nil)
        #expect(next.captures.isEmpty && next.entries.isEmpty && next.boxes.isEmpty && next.homeRecords.isEmpty)
        #expect(next.needsPacking.count == 3 && next.observations.isEmpty && next.done.isEmpty)
        #expect(Set(next.items.map(\.label)) == ["Lamp", "Rug", "Watch"])
        #expect(Set(next.items.map(\.id)).isDisjoint(with: board.items.map(\.id)))
        #expect(next.rooms.contains { $0.name == "Library" && $0.kind == .office })
        #expect(next.items.allSatisfy { $0.disassemblyNotes == nil && !$0.highValue && $0.disposition == .undecided })
        let copy = try #require(next.items.first { $0.label == "Lamp" })
        #expect(copy.fragile && copy.volumeRange.method == "prior_inventory")
        #expect(copy.volumeRange.highCuFt == old.volumeRange.highCuFt)
        #expect(next.items.first { $0.label == "Watch" }?.needsSizing == true)
        let created = try #require(try h.store.envelopes(streamId: start).first)
        #expect(created.priorMoveID == h.moveID)
        let copied = try h.store.envelopes(streamId: copy.id)
        #expect(copied.first?.actor.kind == .user)
        #expect(copied.first?.provenance.contains { $0.source.id.hasSuffix(lamp.uuidString) } == true)
        let events = try h.store.pendingEnvelopes()
        let newRecords = Array(events.suffix(3 + next.rooms.count + next.items.count))
        let encoded = String(decoding: try HomerJSON.encoder.encode(newRecords), as: UTF8.self)
        #expect(!encoded.contains("Private") && !encoded.contains("Example Road"))
        #expect(try h.board.homeRecords[lamp]?.value.serial == "Private serial")
        #expect(try h.board.charges.count == 1)
        #expect(try h.board.boxes.count == 1)
        #expect(try h.board.incidents.contains { $0.id == damaged })
        #expect(throws: NextMoveError.alreadyStarted) { try h.begin(user, context: command) }
        #expect(throws: NextMoveError.alreadyStarted) { try h.begin(user) }
        #expect(try h.store.moves().count == 2)
        #expect(try h.store.homes().count == 4)

        let replica = try HouseholdStore()
        try replica.append(Array(events.reversed()) + events)
        #expect(try replica.moveBoard(id: start)?.items == next.items)
        #expect(try replica.reviewNextMove(from: h.moveID).existing.map(\.id) == [start])
        try h.store.removeItem(h.store.reviewRemoval(of: copy), including: [], context: h.command())
        #expect(try h.store.item(id: lamp)?.label == "Lamp")
        #expect(try h.store.moveBoard(id: start)?.items.count == 2)
    }

    @Test func aNewDeliveryReportOrChangedRoomInvalidatesTheReviewWithoutPartialHomes() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Radio")
        let item = try #require(try h.board.items.first)
        var user = try h.store.reviewNextMove(from: h.moveID)
        #expect(throws: NextMoveError.notDelivered) { try h.begin(user) }
        try h.act(.stage(.delivery))
        try h.act(.condition(item.id, .item, .received, detail: nil, capture: nil))
        user = try h.store.reviewNextMove(from: h.moveID)
        user.draft.selected.insert(item.id)
        try h.homeCard(item.id, "Changed room")
        #expect(throws: NextMoveError.stale) { try h.begin(user) }
        user = try h.store.reviewNextMove(from: h.moveID)
        user.draft.selected.insert(item.id)
        try h.act(.condition(item.id, .item, .missing, detail: nil, capture: nil))
        #expect(throws: NextMoveError.stale) { try h.begin(user) }
        #expect(try h.store.moves().count == 1)
        #expect(try h.store.homes().count == 2)
        #expect(try h.store.reviewNextMove(from: h.moveID).draft.review.lines.isEmpty)
    }
}

extension SeattleNextMoveTests {
    @Test func twoOfflineCopiesStaySeparateAndTheNextStartWarnsAboutBoth() throws {
        let first = try SeattleTestMove(HouseholdStore())
        try first.add("Desk")
        let desk = try #require(try first.board.items.first)
        try first.act(.stage(.delivery))
        try first.act(.condition(desk.id, .item, .received, detail: nil, capture: nil))
        let offline = try HouseholdStore()
        let baseline = try first.store.pendingEnvelopes()
        try offline.append(baseline)
        var one = try first.store.reviewNextMove(from: first.moveID)
        var two = try offline.reviewNextMove(from: first.moveID)
        one.draft.selected = [desk.id]
        two.draft.selected = [desk.id]
        let a = try first.begin(one)
        let b = try offline.openNextMove(two, origin: locality("Bellevue", "WA"), destination: locality("Portland", "OR"),
            when: nil, context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        #expect(a != b)
        try first.store.append(offline.pendingEnvelopes())
        try offline.append(first.store.pendingEnvelopes())
        var third = try offline.reviewNextMove(from: first.moveID)
        #expect(Set(third.existing.map(\.id)) == [a, b])
        #expect(try first.store.reviewNextMove(from: first.moveID).existing == third.existing)
        #expect(try offline.moveBoard(id: a)?.route == .unknown)
        #expect(try offline.moveBoard(id: b)?.route == .interstate)
        third.draft.selected.insert(desk.id)
        #expect(!third.ready)
        #expect(throws: NextMoveError.alreadyStarted) { try first.begin(third) }
        third.createSeparate = true
        #expect(third.ready)
        let c = try first.begin(third)
        #expect(![a, b].contains(c))
        #expect(try first.store.moves().count == 4)
        #expect(throws: NextMoveError.alreadyStarted) { try first.begin(third) }
    }
}
