import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

@Suite struct HomeInventoryTests {
    @Test func defaultsRevealNoHiddenFieldsAndEveryChangeReopensConsent() throws {
        var h = SmallHousehold()
        try h.record(.stage(.closed))
        let item = h.possession("Fridge")
        h.possession("Private safe")
        try h.info(item, warranty: h.today.shifted(50), care: h.today, every: 2)
        var draft = HomeInventoryDraft(h.board)
        #expect(draft.selected.isEmpty && draft.fields.isEmpty && !draft.ready && draft.purpose == nil)
        draft.selected = [item]
        #expect(throws: InventoryCopyError.empty) { try draft.copy(on: h.board, day: h.today) }
        draft.purpose = .coverage
        let basic = try draft.copy(on: h.board, day: h.today)
        #expect(basic.rows.count == 1 && basic.rows.first?.details == [])
        #expect(basic.rows.first?.receiptStatus == "Added later")
        for name in ["PRIVATE", "Example", "1234", "Kitchen", "Private", "Element 4", item.uuidString, h.move.householdId.uuidString] {
            #expect(!String(describing: basic).contains(name))
        }
        draft.fields = [.room]
        #expect(try draft.copy(on: h.board, day: h.today).rows[0].details == ["Room · Kitchen"])
        for sensitive in HomeCopyField.allCases where sensitive.sensitive {
            draft.fields.insert(sensitive)
            #expect(!draft.confirmed && !draft.ready)
            #expect(throws: InventoryCopyError.privateFields) { try draft.copy(on: h.board, day: h.today) }
            draft.confirmed = true
            #expect(draft.ready)
        }
        let full = try draft.copy(on: h.board, day: h.today)
        let row = full.rows[0]
        #expect(row.model == "Element 4" && row.room == "Kitchen" && row.manufacturer == "Example")
        #expect(row.serial == "PRIVATE-01" && row.paid?.amountCents == 123457)
        #expect(row.details.contains("Paid for line · $1,234.57") && row.warranty == h.today.shifted(50))
        #expect(!String(describing: full).contains("Private"))
        draft.purpose = .personal
        #expect(!draft.confirmed)
        draft.confirmed = true
        draft.selected = Set(draft.source.lines.map(\.id))
        #expect(!draft.confirmed)
        draft.confirmed = true
        draft.selected.insert(UUID())
        draft.confirmed = true
        #expect(throws: InventoryCopyError.changed) { try draft.copy(on: h.board, day: h.today) }
    }

    @Test func damageIsCountedAsReportedWhilePartialGroupsAndBoxesStayOut() throws {
        var h = SmallHousehold()
        let ten = h.possession("Dishes", 10, later: false)
        let other = h.possession("Missing", 3, later: false)
        try h.record(.stage(.delivery))
        try h.record(.condition(ten, .item, .countedDelivery, detail: "Private drill", capture: nil,
                               tally: .init(expected: 10, present: 10, damaged: 2, missing: 0)))
        try h.record(.condition(other, .item, .countedDelivery, detail: nil, capture: nil,
                               tally: .init(expected: 3, present: 1, damaged: 0, missing: 1)))
        #expect(HomeInventoryReview(h.board).rooms.isEmpty)
        try h.record(.stage(.closed))
        var draft = HomeInventoryDraft(h.board)
        let review = draft.source
        #expect(review.excluded == 1 && review.lines.count == 1 && review.lines[0].damage == 2)
        draft.selected = review.rooms[0].keys
        draft.purpose = .personal
        let ready = try draft.copy(on: h.board, day: h.today)
        #expect(ready.pieces == 10 && ready.rows[0].receiptStatus == "2 reported damaged")
        #expect(!String(describing: ready).contains("Private drill"))
        try h.record(.condition(ten, .item, .countedDelivery, detail: nil, capture: nil,
                               tally: .init(expected: 10, present: 10, damaged: 0, missing: 0)))
        #expect(!review.matches(h.board))
        #expect(throws: InventoryCopyError.changed) { try draft.copy(on: h.board, day: h.today) }
    }

    @Test func editingEvenToTheSameDetailsOrRemovingAnItemCancelsThePreview() throws {
        var h = SmallHousehold()
        try h.record(.stage(.closed))
        let item = h.possession("Mueble")
        try h.info(item, room: "Salón")
        var draft = HomeInventoryDraft(h.board)
        draft.purpose = .service
        draft.selected = [item]
        let copy = try draft.copy(on: h.board, day: h.today)
        #expect(copy.rows[0].label == "Mueble")
        try h.info(item, room: "Salón")
        #expect(!draft.source.matches(h.board))
        let second = HomeInventoryReview(h.board)
        h.items = []
        #expect(!second.matches(h.board))
        #expect(throws: InventoryCopyError.changed) { try draft.copy(on: h.board, day: h.today) }
    }

    @Test(arguments: ["Call 206-555-0101", "93 Maple Ave NE", "111 Cedar Street", "user@example.org", "gate code 4567", "label\nline", "a\u{202E}b"])
    func contactAndCredentialChecksApplyToOldInventoryToo(_ name: String) throws {
        var h = SmallHousehold()
        try h.record(.stage(.closed))
        let item = h.possession(name)
        var draft = HomeInventoryDraft(h.board)
        draft.purpose = .personal
        draft.selected = [item]
        #expect(throws: InventoryCopyError.unsafe) { try draft.copy(on: h.board, day: h.today) }
    }

    @Test func roomHeadingsMayBeLeftOutWithoutRevealingTheirOrder() throws {
        var h = SmallHousehold()
        try h.record(.stage(.closed))
        let a = h.possession("Alpha", 2)
        let b = h.possession("Beta")
        try h.info(a, room: "Zulu")
        try h.info(b, room: "Attic")
        var draft = HomeInventoryDraft(h.board)
        draft.purpose = .personal
        draft.selected = [a, b]
        let none = try draft.copy(on: h.board, day: h.today)
        #expect(none.rows.map(\.label) == ["Alpha", "Beta"] && none.pieces == 3)
        draft.fields = [.room]
        let rooms = try draft.copy(on: h.board, day: h.today)
        #expect(rooms.rows.map(\.label) == ["Beta", "Alpha"])
    }
}
