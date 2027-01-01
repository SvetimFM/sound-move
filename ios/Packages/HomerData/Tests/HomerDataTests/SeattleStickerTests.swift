import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

@Suite struct SeattleStickerTests {
    private func review(_ h: SeattleTestMove, subject: UUID, codes: String) throws -> StickerReview {
        let index = try StickerIndex(h.board)
        let line = try #require(index.lines.first { $0.id.id == subject })
        var review = StickerReview(line, index: index)
        review.text = codes
        review.checked = true
        return review
    }

    private func save(_ value: StickerReview, _ h: SeattleTestMove) throws {
        try h.store.saveMoveAction(.stickers(value), moveID: h.moveID, householdID: h.householdID,
                                   context: h.command(), custody: h.command())
    }

    @Test func itemAndCartonTombstonesTakeAssignmentsEvenInReverseOrder() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("6 x Chair")
        let chairs = try #require(try h.board.items.first)
        let (boxID, carton) = try BoxCommands.addBox(householdId: h.householdID, homeId: chairs.homeId,
            roomId: h.roomID, number: 2, contentsSummary: "Misc", fragile: false,
            captureIds: [], itemIds: [], context: h.command())
        try h.store.append([carton])
        let draft = try review(h, subject: chairs.id, codes: "R-0001, R-0002")
        try save(draft, h)
        let stale = try h.store.reviewRemoval(of: chairs)
        let mixed = try review(h, subject: boxID, codes: "R-0002")
        #expect(throws: StickerError.collision) { try save(mixed, h) }
        try save(review(h, subject: boxID, codes: "R-0003"), h)
        try save(review(h, subject: chairs.id, codes: "R-0001, R-0012"), h)
        let history = try h.store.pendingEnvelopes()
        let records = try h.board.stickers
        #expect(records.count == 3)
        #expect(throws: StickerError.stale) { try save(draft, h) }
        #expect(throws: MoveInputError.reference) { try h.store.removeItem(stale, including: [], context: h.command()) }
        let current = try h.store.reviewRemoval(of: chairs)
        #expect(current.stickerRecords == 2 && current.reports == 0)
        try h.store.removeItem(current, including: [], context: h.command())
        #expect(try h.board.stickers.count == 1)
        let retained = try #require(try h.board.boxes.first)
        #expect(retained.number == 2 && retained.id == boxID)
        try h.store.append([BoxCommands.deleteBox(householdId: h.householdID, boxId: boxID, context: h.command())])
        let after = try h.store.pendingEnvelopes()
        let deleted = after.filter { $0.streamId == chairs.id || $0.streamId == boxID }
        #expect(deleted.count == 2)
        for ordered in [deleted + history, history + deleted, Array((history + deleted).reversed())] {
            let fresh = try HouseholdStore()
            try fresh.append(ordered)
            try fresh.append(history)
            let board = try #require(try fresh.moveBoard(id: h.moveID))
            #expect(board.stickers.isEmpty && board.items.isEmpty && board.boxes.isEmpty)
            let outstanding = try fresh.pendingEnvelopes()
            let bytes = try HomerJSON.encoder.encode(outstanding)
            #expect(!String(decoding: bytes, as: UTF8.self).contains("R00"))
            let queued = try Set(fresh.pendingEventDeletions().map(\.eventId))
            for entry in history where records.contains(where: { $0.id == entry.streamId }) {
                #expect(queued.contains(entry.id))
                let stream = try fresh.envelopes(streamId: entry.streamId)
                #expect(stream.count == 1)
                guard case .subjectDeleted = stream.first?.event else { Issue.record("Payload survived"); return }
            }
        }
    }

    @Test func erasingAllStickerVersionsRetainsThePieceAndEvidence() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Desk")
        let item = try #require(try h.board.items.first)
        try h.act(.condition(item.id, .item, .beforeLoading, detail: "Small dent", capture: nil))
        try save(review(h, subject: item.id, codes: "BLU012"), h)
        let older = try review(h, subject: item.id, codes: "BLU013")
        try save(older, h)
        let live = try h.store.pendingEnvelopes()
        #expect(throws: StickerError.stale) { try h.store.eraseStickerHistory(older, context: h.command()) }
        let latest = try review(h, subject: item.id, codes: "BLU014")
        try h.store.eraseStickerHistory(latest, context: h.command())
        try h.store.append(live)
        let board = try h.board
        #expect(board.stickers.isEmpty && board.observations.count == 1 && board.items == [item])
        #expect(StickerIndex(board).lookup("BLU012") == .unknown("BLU012"))
        #expect(StickerIndex(board).lookup("BLU013") == .unknown("BLU013"))
        #expect(Reconciliation(board).loaded == 0)
    }
}
