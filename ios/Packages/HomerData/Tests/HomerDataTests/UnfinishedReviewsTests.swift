#if DEBUG
import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct UnfinishedReviewsTests {
    typealias Target = UnfinishedReviews.Target

    func target(_ h: OfflineHouse) throws -> Target {
        let board = try h.household.board
        return try #require(Target(board, household: h.owner))
    }

    func save(_ names: [String], _ h: OfflineHouse, room: RoomProjection? = nil) async throws -> InventoryProposal {
        _ = try h.key
        let place = try room ?? h.guidedRoom.room
        let basis = try h.store.roomSurveyBasis(place, moveID: h.move)
        let survey = RoomSurvey(
            .init(
                floor: nil, surfaces: [],
                objects: names.map {
                    .init(category: $0, widthM: 1.1, lengthM: 0.8, heightM: 1.3, confidence: .high)
                }))
        return try await h.store.saveRoomSurvey(
            survey, in: basis, files: h.files.captures, context: h.household.command())
    }

    func links(_ h: OfflineHouse) throws -> [UnfinishedReviews.Link] {
        let current = try target(h)
        return try h.roomTestQueue.read { try UnfinishedReviews(current, db: $0).links }
    }

    @Test(.timeLimit(.minutes(1))) func B3074FollowOneReviewFromNoItemsToPartialToFinished() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let original = try target(h)
        var stream = h.store.observeUnfinishedReviews(original).makeAsyncIterator()
        let initial = try await stream.next() ?? nil
        #expect(initial?.links.isEmpty == true)
        let batch = try await save(["chair", "table"], h)
        let signal = try await stream.next() ?? nil
        let row = try #require(signal?.links.first)
        #expect(row.id == batch.id && row.summary == "2 to review")
        #expect(row.source == "Room measurement" && row.room.id == h.household.roomID && row.moveID == h.move)
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        let again = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        var reopened = again.store.observeUnfinishedReviews(original).makeAsyncIterator()
        let after = try await reopened.next() ?? nil
        #expect(after == signal)
        let scope = try h.store.walkthroughRoom(row.room, moveID: row.moveID)
        let pending = try scope.stored(row.id)
        let first = try #require(pending.lines.first)
        #expect(try h.household.board.items.isEmpty)
        #expect(try Set(h.store.pendingEnvelopes().map(\.id)) == before)
        let change = try pending.choose(.confirm([first.id]), context: h.household.command())
        try h.store.saveReview(change.proposal, replacing: change.original, committing: change.events, in: scope)
        let partial = try await stream.next() ?? nil
        #expect(partial?.links.first?.summary == "1 to review · 1 saved")
        #expect(throws: GuidedIssue.changed) {
            try h.store.saveReview(change.proposal, replacing: change.original, committing: change.events, in: scope)
        }
        let now = try h.guidedRoom
        let remaining = try now.stored(row.id)
        let last = try #require(remaining.lines.first)
        let skip = try remaining.choose(.skip(last.id), context: h.household.command())
        try h.store.saveReview(skip.proposal, replacing: skip.original, committing: skip.events, in: now)
        let done = try await stream.next() ?? nil
        #expect(done?.links.isEmpty == true)
        let end = try h.guidedRoom
        #expect(end.items.count == 1)
        #expect(try end.stored(batch.id).skipped == 1)
        #expect(try end.stored(batch.id).confirmed.count == 1)
    }

    @Test func B3075EarlierScanOpensItsOwnBatchAndOriginalRoomAfterMoreScans() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let first = try await save(["chair"], h)
        let start = try #require(try links(h).first)
        let second = try await save(["table"], h)
        let third = try await save(["bed"], h)
        let fourth = try await save(["sofa"], h)
        let ordered = [first, second, third, fourth].sorted {
            ($0.createdAt, $0.id.uuidString) > ($1.createdAt, $1.id.uuidString)
        }
        let current = try links(h)
        #expect(current.map(\.id) == ordered.map(\.id))
        let basis = try h.store.walkthroughRoom(start.room, moveID: start.moveID)
        let review = try basis.stored(start.id)
        let line = try #require(review.lines.first)
        #expect(review.proposal.id == first.id && line.candidate.label == "Chair")
        let add = try review.choose(.confirm([line.id]), context: h.household.command())
        try h.store.saveReview(add.proposal, replacing: add.original, committing: add.events, in: basis)
        #expect(try links(h).map(\.id) == current.filter { $0.id != start.id }.map(\.id))
        #expect(try h.household.board.items.map(\.label) == ["Chair"])
    }

    @Test(.timeLimit(.minutes(1))) func B3076RejectWrongHouseholdChangedRoomsAndClosedMove() async throws {
        let h = try OfflineHouse()
        let other = try OfflineHouse()
        defer {
            h.close()
            other.close()
        }
        let original = try await save(["bed"], h)
        let first = try target(h)
        let board = try h.household.board
        #expect(Target(board, household: other.owner) == nil)
        #expect(Target(board, household: nil) == nil)
        let otherReader = try other.roomTestQueue
        await #expect(throws: GuidedIssue.changed) {
            try await otherReader.read { try UnfinishedReviews(first, db: $0) }
        }
        var stream = h.store.observeUnfinishedReviews(first).makeAsyncIterator()
        let prior = try await stream.next() ?? nil
        #expect(prior?.links.map(\.id) == [original.id])
        try h.store.append(
            Commands.addRoom(
                householdId: h.owner, homeId: board.move.originHomeId,
                name: "Kitchen", kind: .other, context: h.household.command()))
        let invalid = try await stream.next() ?? nil
        #expect(invalid == nil)
        let added = try #require(try h.household.board.rooms.first { $0.id != h.household.roomID })
        let next = try await save(["sofa"], h, room: added)
        let updated = try target(h)
        var stream2 = h.store.observeUnfinishedReviews(updated).makeAsyncIterator()
        let current = try await stream2.next() ?? nil
        let rows = try #require(current?.links)
        #expect(rows.count == 2)
        #expect(rows.first { $0.id == original.id }?.room.id == h.household.roomID)
        #expect(rows.first { $0.id == next.id }?.room == added)
        try h.household.act(.stage(.closed))
        let closed = try await stream2.next() ?? nil
        #expect(closed == nil)
        let ended = try h.household.board
        #expect(Target(ended, household: h.owner) == nil)
        #expect(try h.guidedRoom.stored(original.id).lines.count == 1)
    }

    @Test func B3077AReviewMustHaveTheRightMoveAndAvailableSources() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let sample = try await save(["chair"], h)
        func copy(_ move: UUID?, _ source: UUID?, task: String = "roomplan_scan") -> InventoryProposal {
            InventoryProposal(
                id: UUID(), householdId: h.owner, homeId: sample.homeId, roomId: sample.roomId,
                task: task, model: "sample", runId: UUID(), roomNotes: nil, images: [],
                candidates: sample.candidates, createdAt: sample.createdAt,
                roomPlanCaptureId: source, moveId: move)
        }
        let all = [
            copy(nil, sample.roomPlanCaptureId), copy(UUID(), sample.roomPlanCaptureId),
            copy(h.move, UUID()), copy(h.move, sample.roomPlanCaptureId, task: "unknown"),
        ]
        for batch in all { try h.store.saveInventoryProposal(batch) }
        let shown = try links(h)
        #expect(shown.map(\.id) == [sample.id])
        let history = try h.guidedRoom
        #expect(history.reviews.contains { $0.id == all[0].id })
        #expect(!history.reviews.contains { $0.id == all[1].id })
        #expect(!history.reviews.contains { $0.id == all[2].id })
        #expect(!history.reviews.contains { $0.id == all[3].id })
    }

    @Test func B3078ASecondChairAndAnEarlierShortcutCannotBypassReview() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let earlier = try await save(["chair"], h)
        let link = try #require(try links(h).first)
        let later = try await save(["chair"], h)
        let pair = try h.guidedRoom
        let other = try pair.stored(later.id)
        let line = try #require(other.lines.first)
        let add = try other.choose(.confirm([line.id]), context: h.household.command())
        try h.store.saveReview(add.proposal, replacing: add.original, committing: add.events, in: pair)
        let current = try h.store.walkthroughRoom(link.room, moveID: link.moveID)
        let first = try current.stored(link.id)
        #expect(first.proposal.id == earlier.id && first.lines.count == 1 && first.together.isEmpty)
        #expect(try links(h) == [link])
        let duplicate = try #require(first.lines.first)
        let late = try first.choose(.confirm([duplicate.id]), context: h.household.command())
        let source = try #require(earlier.roomPlanCaptureId)
        try h.store.append(
            Commands.deleteCapture(
                householdId: h.owner, captureId: source, context: h.household.command()))
        #expect(try links(h).isEmpty)
        #expect(throws: GuidedIssue.changed) {
            try h.store.walkthroughRoom(link.room, moveID: link.moveID).stored(link.id)
        }
        #expect(throws: GuidedIssue.changed) {
            try h.store.saveReview(late.proposal, replacing: late.original, committing: late.events, in: current)
        }
        let after = try h.guidedRoom
        #expect(after.items.map(\.label) == ["Chair"])
        #expect(try after.stored(later.id).confirmed.count == 1)
    }

    @Test func B3079OpenASavedPhotoReviewWithoutShowingItsContentsInTheLink() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let photo = try h.household.capture(Data([1, 2, 3]), point: .survey)
        let draft = try h.guided(["Music stand"])
        let room = draft.basis.room
        let chosen = try #require(draft.inventory.pending.first)
        let prior = draft.inventory.proposal.resolvingPendingCapture(
            candidateId: chosen.id, captureId: photo, takenAt: Date())
        let batch = InventoryProposal(
            id: UUID(), householdId: h.owner, homeId: room.homeId, roomId: room.id,
            task: "inventory_from_capture", model: "fixture", runId: UUID(), roomNotes: "Practice notes",
            images: prior.images, candidates: prior.candidates, createdAt: Date(), moveId: h.move)
        try h.store.saveInventoryProposal(batch)
        let link = try #require(try links(h).first)
        #expect(link.id == batch.id && link.source == "Room photos" && link.summary == "1 to review")
        let rendered = String(reflecting: link)
        #expect(!rendered.contains("Practice notes") && !rendered.contains("Music stand"))
        let sheet = try h.store.walkthroughRoom(link.room, moveID: link.moveID).stored(link.id)
        #expect(sheet.proposal.roomNotes == "Practice notes")
        #expect(sheet.lines.map(\.candidate.label) == ["Music stand"])
        #expect(try h.household.board.items.isEmpty)
        try h.store.append(
            Commands.deleteCapture(
                householdId: h.owner, captureId: photo, context: h.household.command()))
        #expect(try links(h).isEmpty)
    }
}
#endif
