#if DEBUG
import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

@Suite @MainActor struct PhotoTallySessionTests {
    private func picture() throws -> InspectionPhoto { try InspectionPhoto(SeattleDemo.tabletop(marked: false)) }

    @Test func B2571RejectNonimagesAndOpenOnlyABoundedUprightPreview() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let base = h.folder.appendingPathComponent("fictional-counter-test.jpeg")
        for tag: UInt32 in [1, 8] {
            let bytes = try SeattleDemo.tabletop(marked: false, orientation: tag)
            try bytes.write(to: base)
            let photo = try await InspectionPhoto.forCounting(base)
            #expect(photo.image.width == (tag == 1 ? 864 : 648))
            #expect(photo.image.height == (tag == 1 ? 648 : 864))
            #expect(try Data(contentsOf: base) == bytes)
        }
        try Data("not a picture".utf8).write(to: base)
        await #expect(throws: PhotoReviewError.unreadable) { try await InspectionPhoto.forCounting(base) }
        let file = try FileHandle(forWritingTo: base)
        try file.truncate(atOffset: UInt64(InspectionPhoto.inputLimit + 1))
        try file.close()
        await #expect(throws: PhotoReviewError.tooLarge) { try await InspectionPhoto.forCounting(base) }
        try FileManager.default.removeItem(at: base)
        await #expect(throws: PhotoReviewError.unreadable) { try await InspectionPhoto.forCounting(base) }
    }

    @Test func B2585ToB2587DropLateReadsAndMarksWithoutChangingTheDraft() throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let board = try h.household.board
        let initial = try Set(h.store.pendingEnvelopes().map(\.id))
        var draft = QuickRoom(try #require(board.rooms.first))
        try draft.add(.init("Coffee grinder"))
        let old = draft
        let session = try PhotoTallySession(draft: draft, in: board, owner: h.owner, kind: .dining, language: .es)
        func begin() throws -> UUID { try session.begin(board, owner: h.owner, draft: draft) }
        let first = try begin()
        #expect(throws: PhotoTallyError.changed) { try begin() }
        session.receive(.failure(.tooLarge), for: first)
        #expect(session.notice != nil && session.tally == nil)
        let second = try begin()
        session.reset()
        let third = try begin()
        let image = try picture()
        session.receive(.success(image), for: second)
        #expect(session.phase == .loading && session.image == nil)
        session.receive(.success(image), for: third)
        let chair = try #require(session.tally?.choices.first { $0.id == "chair" })
        #expect(throws: PhotoTallyError.changed) { try session.apply(.choose(chair), photo: second, on: board) }
        try session.apply(.choose(chair), photo: third, on: board)
        try session.apply(.add, photo: third, on: board)
        try session.check(board, owner: h.owner, draft: draft, photo: third)
        guard case .checking(let approval) = session.phase else { Issue.record("Review missing"); return }
        #expect(throws: PhotoTallyError.changed) { try session.apply(.undo, photo: third, on: board) }
        session.back()
        #expect(session.tally?.marks.count == 1)
        try session.apply(.undo, photo: third, on: board)
        #expect(throws: PhotoTallyError.empty) { try session.check(board, owner: h.owner, draft: draft, photo: third) }
        try session.apply(.add, photo: third, on: board)
        try session.check(board, owner: h.owner, draft: draft, photo: third)
        guard case .checking(let revision) = session.phase else { Issue.record("New review missing"); return }
        #expect(approval != revision)
        #expect(throws: PhotoTallyError.changed) {
            try session.use(board, owner: h.owner, draft: draft, revision: approval)
        }
        #expect(throws: PhotoTallyError.changed) {
            try session.use(board, owner: UUID(), draft: draft, revision: revision)
        }
        #expect(session.phase == .closed && session.image == nil && session.tally == nil)
        session.receive(.success(image), for: third)
        #expect(throws: PhotoTallyError.changed) { try begin() }
        #expect(session.image == nil && old == draft)
        try h.noNewData(initial)
    }

    @Test func B2583B2584B2588AndB2589NoMediaAndNoTruckHandoffAfterRestart() throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.store.setOnlinePaused(true, from: h.store.onlineSettings())
        let board = try h.household.board
        let initial = try Set(h.store.pendingEnvelopes().map(\.id))
        var draft = QuickRoom(try #require(board.rooms.first))
        try draft.add(.init("Chair", count: "1", size: .chair))
        let session = try PhotoTallySession(draft: draft, in: board, owner: h.owner, kind: .dining, language: .es)
        let token = try session.begin(board, owner: h.owner, draft: draft)
        session.receive(.success(try picture()), for: token)
        let tally = try #require(session.tally)
        let chair = try #require(tally.choices.first { $0.id == "chair" })
        let box = try #require(tally.choices.first { $0.id == "carton" })
        for action: PhotoTallySession.Action in [
            .choose(chair), .tap(30, 40, 450, 350), .tap(250, 40, 450, 350), .choose(box), .add, .add,
        ] {
            try session.apply(action, photo: token, on: board)
        }
        try session.check(board, owner: h.owner, draft: draft, photo: token)
        guard case .checking(let revision) = session.phase else { Issue.record("Missing review"); return }
        let checked = try session.use(board, owner: h.owner, draft: draft, revision: revision)
        #expect(session.image == nil && session.tally == nil && session.phase == .closed)
        #expect(throws: PhotoTallyError.changed) {
            try session.use(board, owner: h.owner, draft: draft, revision: revision)
        }
        #expect(checked.summary == "3 loose · 2 boxes")
        try h.noNewData(initial)
        var review = try QuickRoomReview(checked, on: board)
        #expect(!review.ready && review.duplicates.count == 2)
        #expect(throws: RoomListError(.approval)) { try h.store.saveQuickRoom(review, context: h.household.command()) }
        review.confirmCounts(true)
        #expect(throws: RoomListError(.duplicate)) { try h.store.saveQuickRoom(review, context: h.household.command()) }
        review.confirmDuplicates(true)
        try h.store.saveQuickRoom(review, context: h.household.command())
        #expect(throws: RoomListError(.stale)) { try h.store.saveQuickRoom(review, context: h.household.command()) }
        let reload = try HouseholdStorage(root: h.folder, keyStore: h.keys).store
        let updated = try #require(try reload.moveBoard(id: h.move))
        #expect(Set(updated.items.map(\.label)) == ["Chair", "Silla"])
        #expect(updated.items.map(\.quantity).sorted() == [1, 2])
        #expect(updated.boxes.map(\.number) == [1, 2])
        #expect(updated.boxes.allSatisfy { $0.captureIds.isEmpty && $0.custodyByPoint.isEmpty })
        #expect(Reconciliation(updated).itemCount.unchecked == 3)
        #expect(try reload.captures(roomId: h.household.roomID).isEmpty)
        #expect(try reload.allInventoryProposals(roomId: h.household.roomID).isEmpty)
        #expect(try reload.pendingBlobUploads().isEmpty)
        let wire = String(decoding: try HomerJSON.encoder.encode(reload.pendingEnvelopes()), as: UTF8.self)
        for privateValue in [token.uuidString, session.id.uuidString, revision.uuidString, "spot", "imageData", "PhotoTally"] {
            #expect(!wire.localizedCaseInsensitiveContains(privateValue))
        }
    }
}
#endif
