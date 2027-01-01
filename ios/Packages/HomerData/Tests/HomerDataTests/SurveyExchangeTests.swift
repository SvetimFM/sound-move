#if DEBUG
import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// A supplied reading, never an assertion about real object detection.
@Suite struct SurveyExchangeTests {
    private let passphrase = "Práctica · six chairs & café"

    @Test func B3092ToB3095ReviewAndExportJustTheCheckedPieces() async throws {
        let home = try OfflineHouse()
        defer { home.close() }
        _ = try home.key
        _ = try home.store.setOnlinePaused(true, from: home.store.onlineSettings())
        let m = home.household
        let scans = ThreeRoomTests()
        let proposal = try await scans.record(
            [scans.object("chair", 2, 2, 2.5), scans.object("table", 5, 3, 2),
             scans.object("sink", 2, 2, 1)], in: "Kitchen", at: home)
        let first = try home.guidedRoom
        let review = try first.stored(proposal.id)
        #expect(review.lines.map(\.candidate.label).sorted() == ["Chair", "Table"])
        #expect(try PhoneList(m.board).lines.isEmpty)
        let chair = try #require(review.lines.first { $0.candidate.label == "Chair" })
        let correction = try review.choose(
            .edit(chair.id, label: "Dining chairs", category: chair.candidate.category,
                  quantity: 6, notes: "Detach the leather cushions"), context: m.command())
        try scans.apply(correction, to: first, using: home.store)
        let second = try home.guidedRoom
        let edited = try second.stored(proposal.id)
        #expect(edited.lines.first { $0.id == chair.id }?.candidate.sizingChanged == true)
        let keep = try edited.choose(.confirm([chair.id]), context: m.command())
        try scans.apply(keep, to: second, using: home.store)
        try m.add("Lamp")
        let board = try m.board
        let chairs = try #require(board.items.first { $0.label == "Dining chairs" })
        #expect(chairs.quantity == 6 && chairs.needsSizing && board.transportSize == nil)
        #expect(chairs.currentVolume == nil && chairs.currentWeight == nil)
        let held = PhoneList(board)
        #expect(held.held.count == 2 && held.lines.isEmpty && held.summary.problem == .empty)
        let before = MovingListReview(board)
        #expect(before.ready.pieces == 1 && before.checkFirst.map(\.id) == [chairs.id])

        var size = InventoryCorrection(chairs)
        size.basis = .estimate
        size.size = .chair
        let changes = try size.review(in: board, context: m.command())
        try home.store.updateItem(chairs, with: changes)
        let sized = try m.board
        let resized = try #require(sized.items.first { $0.id == chairs.id })
        #expect(resized.rangeQuantity == 6 && !resized.needsSizing)
        #expect(resized.volumeRange.lowCuFt == 30 && resized.volumeRange.highCuFt == 108)
        #expect(resized.weightRange.lowLb == 48 && resized.weightRange.highLb == 360)
        #expect(!held.matches(sized))
        var plan = MovingListReview(sized)
        #expect(plan.selected.isEmpty && plan.checkFirst.isEmpty)
        plan.includeAll(true)
        let decision = try home.store.confirmMovingList(plan, context: m.command())
        #expect(decision.count.pieces == 7 && decision.count.lines == 2)

        let restarted = try HouseholdStorage(root: home.folder, keyStore: home.keys)
        let saved = try #require(try restarted.store.moveBoard(id: home.move))
        let reopened = try restarted.store.walkthroughRoom(first.room, moveID: home.move)
        #expect(try reopened.stored(proposal.id).lines.map(\.candidate.label) == ["Table"])
        #expect(saved.captures.count == 1 && saved.items.count == 2)
        #expect(saved.items.first { $0.id == chairs.id }?.disassemblyNotes == "Detach the leather cushions")
        let count = try restarted.store.eventCount()
        var list = PhoneList(saved)
        #expect(list.held.isEmpty && list.summary.loose == 7 && list.summary.cartons == 0)
        #expect(!list.approved && !list.useRoomNames && !list.useLabels)
        list.confirm(true)
        let masked = try PhoneListFile.read(list.approvedData())
        #expect(masked.map(\.label) == ["Piece 1", "Piece 2"])
        #expect(masked.allSatisfy { $0.room == "Room A" })
        list.names(rooms: false, items: true)
        #expect(throws: PhoneListError.confirmation) { try list.approvedData() }
        list.confirm(true)
        let text = String(decoding: try list.approvedData(), as: UTF8.self)
        for word in ["Table", "Sink", "Kitchen", "leather", "packed_size", "roomplan",
                     home.owner.uuidString, chairs.id.uuidString, proposal.id.uuidString] {
            #expect(!text.localizedCaseInsensitiveContains(word))
        }
        let data = try ProtectedRoomList.prepare(list, passphrase, passphrase)
        let rows = try ProtectedRoomList(data).open(passphrase)
        #expect(rows == list.summary.selected.map(\.value))
        #expect(rows.map(\.label).sorted() == ["Dining chairs", "Lamp"])
        #expect(rows.first { $0.label == "Dining chairs" }?.quantity == 6)
        #expect(rows.first { $0.label == "Lamp" }?.quantity == 1)
        #expect(rows.allSatisfy { $0.room == "Room A" && $0.disposition == .move && $0.type == .item })
        #expect(try restarted.store.eventCount() == count)

        if let folder = ProcessInfo.processInfo.environment["HOMER_TEST_SURVEY_DIRECTORY"], !folder.isEmpty {
            let out = URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent("practice-survey.json")
            try data.write(to: out, options: .withoutOverwriting)
        }
    }

    @Test func B3098ReopenAnEstimateForTheReviewedScanAsANewMove() throws {
        let path = ProcessInfo.processInfo.environment["HOMER_TEST_SURVEY_RETURN"]
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        let source = path.flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            ?? root.appendingPathComponent("schemas/vectors/practice-survey-move.json")
        let returned = try SeattleCopyReader(source).unlock("Practice only 🌲 · Mudanza del café")
        let home = try OfflineHouse()
        defer { home.close() }
        _ = try home.store.setOnlinePaused(true, from: home.store.onlineSettings())
        let m = home.household
        try m.add("Desk")
        let prior = try m.board
        let copy = try returned.prepare(in: home.owner, context: m.command())
        try home.store.saveSeattleImport(copy)
        let db = try HouseholdStorage(root: home.folder, keyStore: home.keys)
        let b = try #require(try db.store.moveBoard(id: copy.moveID))
        #expect(copy.moveID != m.moveID)
        let original = try m.board
        #expect(original.items == prior.items && original.offers == prior.offers)
        // Whole moves keep the guide's printed item numbers. Check them
        // against the source rows even if a later export orders them differently.
        let pieces = returned.book.items
        #expect(pieces.map(\.label).sorted() == ["Dining chairs", "Lamp"])
        #expect(pieces.map(\.number).sorted() == [1, 2])
        let expected = pieces.map { "Item 0\($0.number) · \($0.label)" }
        #expect(b.items.map(\.label).sorted() == expected.sorted())
        let sourceChairs = try #require(pieces.first { $0.label == "Dining chairs" })
        let tagged = "Item 0\(sourceChairs.number) · Dining chairs"
        let imported = try #require(b.items.first { $0.label == tagged })
        #expect(imported.quantity == 6 && imported.needsSizing == false)
        #expect(b.moving.map(\.quantity).sorted() == [1, 6])
        #expect(b.rooms.map(\.name) == ["Room A"])
        #expect(b.captures.isEmpty && b.observations.isEmpty && b.boxes.isEmpty)
        #expect(b.items.allSatisfy { $0.disassemblyNotes == nil && $0.dimensionRange == nil })
        #expect(try db.store.pendingBlobUploads().isEmpty)
        #expect(try db.store.documents(moveId: copy.moveID).isEmpty)
        #expect(b.offers.count == 1 && b.selected == nil && b.scopes.count == 1)
        let offer = try #require(b.offers.first)
        #expect(offer.value.terms.total?.amountCents == 85000)
        let result = ScopeReview(b, offer: offer)
        #expect(result.saved && result.unchecked == 1 && result.differences.count == 1)
        #expect(result.differences.first?.quoted == 4)
        #expect(result.differences.first?.piece.label == tagged)
        #expect(result.differences.first?.id == imported.id)
        #expect(result.differences.first?.piece.quantity == 6)
        #expect(result.plannedBoxes == 34 && result.quotedBoxes == 18)
        let plain = result.discrepancyRequest(includeLabels: false)
        #expect(plain.contains("18 boxes. I expect 34"))
        #expect(!plain.contains("Lamp") && !plain.contains("Dining") && !plain.contains("Room A"))
        let named = result.discrepancyRequest(includeLabels: true)
        #expect(named.contains("4 on your list, 6 expected"))
        #expect(!named.contains("Room A") && !named.contains("Lamp"))
        try SeattleTestMove.acknowledgeExample("survey", at: source)
    }
}
#endif
