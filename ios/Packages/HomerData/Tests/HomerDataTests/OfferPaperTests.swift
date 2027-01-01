import CoreGraphics
import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

@Suite @MainActor struct OfferPaperTests {
    private func prepare(_ h: OfflineHouse) throws -> OfferScopeDraft {
        _ = try h.store.setOnlinePaused(true, from: h.store.onlineSettings())
        let m = h.household
        try m.add("6 x Dining chair\nLamp")
        let terms = try OfferReading(pasted: "Company: Practice Movers\nTotal: $850").terms
        let id = try m.act(.offer(terms, kind: .estimate, baseline: nil, document: nil))
        _ = try m.act(.offer(terms, kind: .estimate, baseline: nil, document: nil))
        let board = try m.board
        var draft = OfferScopeDraft(board, offer: try #require(board.offers.first { $0.id == id }))
        draft.basis = .manual
        draft.planned = "34"
        return draft
    }

    private func open(_ h: OfflineHouse, _ draft: OfferScopeDraft?) async throws -> PrintedListSession {
        let first = try h.household.board
        let session = try #require(PrintedListSession(first, owner: h.owner, offer: draft))
        let token = try #require(session.begin())
        let canvas = try #require(CGContext(data: nil, width: 480, height: 720, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        canvas.setFillColor(CGColor(gray: 1, alpha: 1))
        canvas.fill(CGRect(x: 0, y: 0, width: 480, height: 720))
        canvas.setFillColor(CGColor(gray: 0, alpha: 1))
        canvas.fill(CGRect(x: 40, y: 100, width: 400, height: 30))
        let picture = DocumentCameraPicture(try #require(canvas.makeImage()), orientation: .right)
        let page = try await PrintedPage.fromScanner(picture)
        session.receive(.success(page), for: token)
        return session
    }

    private func read(_ session: PrintedListSession) async throws -> PrintedList {
        await session.read { _ in
            [.init(reading: .init("77 Dining chairs", confidence: 1), bounds: CGRect(x: 0.1, y: 0.8, width: 0.6, height: 0.08)),
             .init(reading: .init("Lamp", confidence: 0.25), bounds: .zero),
             .init(reading: .init("18 Boxes", confidence: 0.99), bounds: CGRect(x: 0.1, y: 0.3, width: 0.6, height: 0.08)),
             .init(reading: .init("Code 0000", confidence: 1), bounds: .zero)]
        }
        return try #require(session.review)
    }

    private func write(_ session: PrintedListSession) throws -> PrintedListSession.OfferCheck {
        let id = try #require(session.page?.id)
        let line = try #require(session.beginWriting(id))
        try session.write(line, name: "Boxes", count: "18", window: .init(96))
        return try session.prepareOfferCheck()
    }

    @Test func B2772B2773B2775NeverInheritAnItemNumberOrLoseACorrection() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let draft = try prepare(h)
        let s = try await open(h, draft)
        let list = try await read(s)
        #expect(s.isOffer && list.omitted == 1 && list.rows.count == 3)
        #expect(list.rows[0].suggestedCount == 77)
        #expect(list.rows.allSatisfy { s.suggestedCount($0) == nil })
        s.keep(list.rows[0], on: list.page)
        #expect(s.notice == .count && s.review?.pieces == 0)
        #expect(throws: PrintedListIssue.selection) { try s.prepareOfferCheck() }
        try s.edit(list.rows[0], label: "Dining chairs", count: "4", on: list.page)
        for bad in ["", "0", "1.2", "501"] {
            #expect(throws: PrintedListIssue.count) {
                try s.edit(list.rows[0], label: "Chair", count: bad, on: list.page)
            }
        }
        #expect(throws: PrintedListIssue.offerLine) {
            try s.edit(list.rows[0], label: "Optional chairs", count: "5", on: list.page)
        }
        #expect(s.review?.checked[0]?.text == "4 × Dining chairs")
        let id = try #require(s.page?.id)
        let typed = try #require(s.beginWriting(id))
        #expect(throws: PrintedListIssue.offerLine) {
            try s.write(typed, name: "Lamps excluded", count: "3", window: .init(45))
        }
        #expect(s.draft == typed && s.review?.lineCount == 1)
        try s.write(typed, name: "Lámparas", count: "3", window: .init(45))
        #expect(s.review?.lineCount == 2)
        let confirmation = try s.prepareOfferCheck()
        #expect(confirmation.lines == 2 && confirmation.pieces == 7)
        s.cancelOfferCheck(confirmation)
        #expect(throws: PrintedListIssue.changed) {
            try s.finishOffer(h.household.board, owner: h.owner, target: draft, confirming: confirmation)
        }
        #expect(s.review?.pieces == 7)
    }

    @Test func B2774B2777B2778B2779OnlyOnceAndOnlyToTheRightEditor() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let draft = try prepare(h)
        let board = try h.household.board
        let offer = try await open(h, draft)
        let original = try #require(offer.page?.id)
        await offer.turn(original)
        #expect(offer.page?.id != original)
        let first = try write(offer)
        let home = try await open(h, nil)
        let list = try await read(home)
        #expect(home.suggestedCount(list.rows[0]) == 77)
        home.keep(list.rows[2], on: list.page)
        #expect(throws: PrintedListIssue.changed) { try home.prepareOfferCheck() }
        #expect(throws: PrintedListIssue.changed) {
            try home.finishOffer(board, owner: h.owner, target: draft, confirming: first)
        }
        #expect(try home.finish(board, owner: h.owner) == "18 × Boxes")
        #expect(throws: PrintedListIssue.changed) { try offer.finish(board, owner: h.owner) }
        let another = try await open(h, draft)
        let foreign = try write(another)
        #expect(throws: PrintedListIssue.changed) {
            try offer.finishOffer(board, owner: h.owner, target: draft, confirming: foreign)
        }
        let prior = try #require(offer.review?.entries.first)
        let id = try #require(offer.page?.id)
        let edit = try #require(offer.beginWriting(id, replacing: prior))
        try offer.write(edit, name: "Boxes", count: "17", window: .init(92))
        #expect(throws: PrintedListIssue.changed) {
            try offer.finishOffer(board, owner: h.owner, target: draft, confirming: first)
        }
        let next = try offer.prepareOfferCheck()
        offer.cancelOfferCheck(first)
        #expect(try offer.finishOffer(board, owner: h.owner, target: draft, confirming: next) == "17 × Boxes")
        #expect(offer.page == nil && offer.phase == .closed && offer.review == nil)
        #expect(throws: PrintedListIssue.changed) {
            try offer.finishOffer(board, owner: h.owner, target: draft, confirming: next)
        }
    }

    @Test func B2780B2781EveryOfferAndPendingCountMustStillMatch() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let draft = try prepare(h)
        let board = try h.household.board
        let other = try #require(board.offers.first { $0.id != draft.offerID })
        let piece = try #require(board.moving.first?.id)
        var changed = [OfferScopeDraft(board, offer: other)]
        var copy = draft
        copy.counts[piece] = "8"
        changed.append(copy)
        copy = draft
        copy.basis = .automatic
        changed.append(copy)
        copy = draft
        copy.planned = "31"
        changed.append(copy)
        copy = draft
        copy.quotedBoxes = "24"
        changed.append(copy)
        for different in changed {
            let s = try await open(h, draft)
            let check = try write(s)
            #expect(!different.sameCountForm(as: draft))
            #expect(throws: PrintedListIssue.changed) {
                try s.finishOffer(board, owner: h.owner, target: different, confirming: check)
            }
            #expect(s.phase == .closed && s.page == nil)
        }
        let stale = try await open(h, draft)
        let receipt = try write(stale)
        let revised = try OfferReading(pasted: "Company: Practice Movers\nTotal: $910").terms
        try h.household.act(.offer(revised, kind: .proposed, baseline: draft.offerID, document: nil))
        let updated = try h.household.board
        #expect(PrintedListSession(updated, owner: h.owner, offer: draft) == nil)
        #expect(!stale.current(updated, owner: h.owner))
        #expect(throws: PrintedListIssue.changed) {
            try stale.finishOffer(updated, owner: h.owner, target: draft, confirming: receipt)
        }
        #expect(stale.phase == .closed && stale.page == nil)
    }

    @Test func B2780B2786ResetReplacedHouseholdAndChangedInventory() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let draft = try prepare(h)
        let board = try h.household.board
        for mode in 0...4 {
            let s = try await open(h, draft)
            let check = try write(s)
            if mode == 0 { s.close() }
            if mode == 1 { s.reset() }
            if mode == 4 { try h.household.add("Rug") }
            let latest = try h.household.board
            let target = mode == 2 ? nil : draft
            let owner = mode == 3 ? UUID() : h.owner
            #expect(throws: PrintedListIssue.changed) {
                try s.finishOffer(latest, owner: owner, target: target, confirming: check)
            }
            #expect(s.page == nil && s.review == nil)
            #expect(throws: PrintedListIssue.changed) {
                try s.finishOffer(board, owner: h.owner, target: draft, confirming: check)
            }
        }
    }

    @Test func B2782ToB2785B2795TwoGapsAnUnknownAndNoOtherWrites() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let draft = try prepare(h)
        let before = try h.household.board
        let all = try Set(h.store.pendingEnvelopes().map(\.id))
        let offer = try #require(before.offers.first { $0.id == draft.offerID })
        let s = try await open(h, draft)
        let list = try await read(s)
        try s.edit(list.rows[0], label: "Dining chairs", count: "4", on: list.page)
        let check = try write(s)
        let text = try s.finishOffer(before, owner: h.owner, target: draft, confirming: check)
        #expect(text == "4 × Dining chairs\n18 × Boxes")
        #expect(check.pieces == 22 && check.lines == 2)
        var review = try OfferListReview(text, draft: draft)
        #expect(review.kind == .paste && review.rows.allSatisfy { $0.page == nil })
        #expect(review.summary.open.map(\.label) == ["Lamp"])
        #expect(review.summary.gaps.count == 2)
        #expect(review.summary.gaps.map(\.quantity).sorted() == [4, 18])
        #expect(review.summary.gaps.compactMap { $0.target.expected }.sorted() == [6, 34])
        #expect(throws: OfferRowError(.consent)) { try review.applying(to: draft, source: text, board: before) }
        review.approved = true
        #expect(throws: OfferRowError(.stale)) { try review.applying(to: draft, source: text + " ", board: before) }
        let filled = try review.applying(to: draft, source: text, board: before)
        #expect(filled.quotedBoxes == "18" && filled.counts.values.sorted() == ["4"])
        #expect(try Set(h.store.pendingEnvelopes().map(\.id)) == all)
        _ = try h.store.saveMoveAction(.scope(filled), moveID: h.move, householdID: h.owner,
            context: h.household.command(), custody: h.household.command())
        let db = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        let reopened = try #require(try db.store.moveBoard(id: h.move))
        let result = ScopeReview(reopened, offer: offer)
        #expect(result.unchecked == 1 && result.differences.count == 1)
        #expect(result.differences.first?.quoted == 4 && result.differences.first?.piece.quantity == 6)
        let question = result.discrepancyRequest(includeLabels: false)
        #expect(question.contains("1 different item count"))
        #expect(question.contains("check the quantity on 1 line of my inventory"))
        #expect(question.contains("18 boxes. I expect 34"))
        #expect(!question.contains("omission") && !question.contains("Lamp") && !question.contains("Dining"))
        let detailed = result.discrepancyRequest(includeLabels: true)
        #expect(detailed.contains("4 on your list, 6 expected"))
        #expect(!detailed.contains("Lamp") && !detailed.contains("Kitchen"))
        #expect(result.plannedBoxes == 34 && result.quotedBoxes == 18)
        #expect(reopened.offers == before.offers && reopened.items == before.items)
        #expect(reopened.scopes.count == 1 && reopened.scopes[offer.id] != nil)
        #expect(try db.store.captures(roomId: h.household.roomID).isEmpty)
        #expect(try db.store.documents(moveId: h.move).isEmpty)
        #expect(try db.store.pendingBlobUploads().isEmpty)
        let added = try db.store.pendingEnvelopes().filter { !all.contains($0.id) }
        let payload = String(decoding: try HomerJSON.encoder.encode(added), as: UTF8.self)
        for word in ["Code 0000", "77 Dining", "Dining chairs", "18 × Boxes", list.page.uuidString, check.id.uuidString] {
            #expect(!payload.contains(word))
        }
    }
}
