#if DEBUG
import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// Closing a move is an independent event. No room, item, measurement
/// or proposed line has to change for a review to become read-only.
@Suite struct ClosedInventoryTests {
    @Test func B3061PreviouslyOpenedMeasurementCannotAddAnItemAfterMoveIn() async throws {
        let house = try OfflineHouse()
        defer { house.close() }
        _ = try house.key
        let survey = RoomSurvey(
            .init(
                floor: nil, surfaces: [],
                objects: [
                    .init(category: "chair", widthM: 0.6, lengthM: 0.7, heightM: 1.0, confidence: .high)
                ]))
        let batch = try await house.store.saveRoomSurvey(
            survey, in: house.guidedRoom, files: house.files.captures,
            context: house.household.command())
        let open = try house.guidedRoom
        let capture = try #require(open.measured)
        let original = try open.stored(batch.id)
        let selected = try #require(original.lines.first)
        #expect(throws: MoveInputError.reference) {
            try house.store.saveReview(original.proposal, replacing: original.proposal, committing: [])
        }
        let late = try original.choose(.confirm([selected.id]), context: house.household.command())
        try house.household.act(.stage(.closed))
        let before = try Set(house.store.pendingEnvelopes().map(\.id))
        #expect(throws: GuidedIssue.changed) {
            try house.store.saveReview(
                late.proposal, replacing: late.original, committing: late.events, in: open)
        }
        let closed = try house.guidedRoom
        let reopened = try closed.stored(batch.id)
        let skip = try original.choose(.skip(selected.id), context: house.household.command())
        #expect(reopened == original)
        #expect(throws: GuidedIssue.changed) {
            try house.store.saveReview(
                skip.proposal, replacing: skip.original, committing: skip.events, in: closed)
        }
        #expect(try Set(house.store.pendingEnvelopes().map(\.id)) == before)
        let reload = try HouseholdStorage(root: house.folder, keyStore: house.keys)
        let history = try reload.store.walkthroughRoom(open.room, moveID: house.move)
        #expect(history.items.isEmpty)
        #expect(try history.stored(batch.id) == original)
        let saved = try await reload.store.readRoomSurvey(
            capture, room: open.room, moveID: house.move, files: reload.captures)
        #expect(saved == survey.chosenSummary)
    }

    @Test(.timeLimit(.minutes(1))) func B3061WatchTheMoveIndependentlyOfTheCoveredScreen() async throws {
        let house = try OfflineHouse()
        defer { house.close() }
        let open = try house.guidedRoom
        var camera = house.store.observeCaptureAccess(open).makeAsyncIterator()
        let first = try await camera.next()
        #expect(first == true)
        _ = try house.household.capture(Data([1, 2, 3]), point: .survey)
        let reader = try house.roomTestQueue
        #expect(try await reader.read { try open.permitsCapture($0) })
        try house.household.act(.stage(.closed))
        let stopped = try await camera.next()
        #expect(stopped == false)
        await house.store.waitForCaptureEnd(open)
        try house.household.act(.stage(.delivery))
        await house.store.waitForCaptureEnd(open)
        let fresh = try house.guidedRoom
        #expect(try await reader.read { try fresh.permitsCapture($0) })
    }

    @Test func B3062PreparedWalkthroughCannotCommitPhotosAfterMoveIn() async throws {
        let house = try OfflineHouse()
        defer { house.close() }
        _ = try house.key
        let review = try house.guided(["Bench"])
        let preview = try review.inventory.preview(.batch)
        let prepared = try house.store.prepareGuided(
            review, choosing: preview, files: house.files.captures, context: house.household.command())
        try house.household.act(.stage(.closed))
        let before = try Set(house.store.pendingEnvelopes().map(\.id))
        #expect(throws: GuidedIssue.changed) {
            try prepared.save(files: house.files.captures, queue: house.roomTestQueue)
        }
        #expect(throws: GuidedIssue.changed) {
            try house.guidedRoom.start(.init(), files: house.files.captures)
        }
        try house.noNewData(before)
    }

    @Test func B3064ReopeningRequiresAFreshPhotoChoiceAndRoom() throws {
        let house = try OfflineHouse()
        defer { house.close() }
        let photo = try house.household.capture(Data([0, 1, 2]), point: .survey)
        let old = try house.guidedRoom
        let original = try house.store.scanReview(room: old.room, moveID: house.move)
        let selection = try original.choose([photo], includeMeasurement: false)
        try house.household.act(.stage(.closed))
        try house.household.act(.stage(.delivery))
        #expect(try house.household.board.stage == .delivery)
        let now = try house.guidedRoom
        #expect(now != old)
        #expect(throws: MoveInputError.reference) { try house.store.checkScan(selection) }
        let fresh = try house.store.scanReview(room: now.room, moveID: house.move)
        try house.store.checkScan(fresh.choose([photo], includeMeasurement: false))
        _ = try now.start(.init(), files: house.files.captures)
    }

    @Test func B3063AnOpenPhotoChoiceCannotAuthorizeWorkAfterMoveIn() throws {
        let house = try OfflineHouse()
        defer { house.close() }
        let photo = try house.household.capture(Data([0, 1, 2]), point: .survey)
        let room = try house.guidedRoom.room
        let original = try house.store.scanReview(room: room, moveID: house.move)
        let selection = try original.choose([photo], includeMeasurement: false)
        try house.store.checkScan(selection)
        try house.household.act(.stage(.closed))
        #expect(throws: MoveInputError.reference) { try house.store.checkScan(selection) }
        #expect(throws: MoveInputError.reference) {
            try house.store.scanReview(room: room, moveID: house.move)
        }
        #expect(try house.store.captures(roomId: room.id).map(\.id) == [photo])
    }
}
#endif
