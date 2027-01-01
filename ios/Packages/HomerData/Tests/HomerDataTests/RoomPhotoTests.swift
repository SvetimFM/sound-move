#if DEBUG
import CryptoKit
import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

private extension OfflineHouse {
    func keep(_ draft: RoomPhotoDraft, basis: WalkthroughRoom? = nil) async throws -> UUID {
        try await store.saveRoomPhoto(
            draft, in: basis ?? guidedRoom, files: files.captures, context: household.command())
    }
}

@Suite struct RoomPhotoTests {
    @Test func B2643PreviewTheExactUprightPictureFromEitherSourceBeforeSaving() async throws {
        for camera in [false, true] {
            let h = try OfflineHouse()
            defer { h.close() }
            _ = try h.key
            _ = try h.store.setOnlinePaused(true, from: h.store.onlineSettings())
            let start = try Set(h.store.pendingEnvelopes().map(\.id))
            let original = try SeattleDemo.tabletop(marked: false, orientation: 6)
            let url = h.folder.appendingPathComponent("fictional.jpg")
            try original.write(to: url)
            let draft = try await (camera ? RoomPhotoDraft.fromCamera(original) : RoomPhotoDraft.fromPicker(url))
            let preview = try await InspectionPhoto.forCounting(original)
            #expect(preview.image.width == 648 && preview.image.height == 864)
            #expect(draft.preview.image.width == 648 && draft.preview.image.height == 864)
            #expect(draft.source == (camera ? .camera : .photoLibrary))
            #expect(try Data(contentsOf: url) == original)
            try FileManager.default.removeItem(at: url)
            try h.noNewData(start)
            let id = try await h.keep(draft)
            let restarted = try HouseholdStorage(root: h.folder, keyStore: h.keys)
            let room = try h.guidedRoom.room
            let current = try restarted.store.roomSurveyBasis(room, moveID: h.move)
            #expect(current.items.isEmpty && current.reviews.isEmpty && current.captures.count == 1)
            let photo = try #require(current.captures.first)
            #expect(photo.id == id && photo.moveId == h.move && photo.roomId == room.id)
            #expect(photo.source == draft.source && photo.custodyPoint == .survey && photo.householdId == h.owner)
            let sealed = try #require(try restarted.captures.loadCiphertext(captureId: id))
            #expect(sealed.range(of: draft.encoded.imageData) == nil)
            #expect(try restarted.captures.reviewedImage(photo) == draft.encoded.imageData)
            #expect(try restarted.store.pendingBlobUploads().map(\.captureId) == [id])
            #expect(try restarted.store.pendingEnvelopes().count == start.count + 1)
            let review = try restarted.store.scanReview(room: room, moveID: h.move)
            #expect(review.photos == [photo] && review.used.isEmpty)
            #expect(throws: MoveInputError.reference) { try review.choose([], includeMeasurement: false) }
            #expect(try review.choose([id], includeMeasurement: false).images == [photo])
        }
    }

    @Test func B2644UnreadableAndOversizeAndMissingFilesStayOut() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let start = try Set(h.store.pendingEnvelopes().map(\.id))
        let file = h.folder.appendingPathComponent("small.png")
        await #expect(throws: PhotoReviewError.unreadable) { try await RoomPhotoDraft.fromPicker(file) }
        let binary = Data("a test, not an image".utf8)
        try binary.write(to: file)
        await #expect(throws: PhotoReviewError.unreadable) { try await RoomPhotoDraft.fromPicker(file) }
        await #expect(throws: PhotoReviewError.unreadable) { try await RoomPhotoDraft.fromCamera(binary) }
        await #expect(throws: PhotoReviewError.unreadable) { try await InspectionPhoto.forCounting(binary) }
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: UInt64(InspectionPhoto.inputLimit + 1))
        try handle.close()
        await #expect(throws: PhotoReviewError.tooLarge) { try await RoomPhotoDraft.fromPicker(file) }
        #expect(RoomPhotoIssue.reading(PhotoReviewError.tooLarge) == .large)
        #expect(RoomPhotoIssue.reading(PhotoReviewError.unreadable) == .unreadable)
        try FileManager.default.removeItem(at: file)
        try h.noNewData(start)
    }

    @Test @MainActor func B2645LateOrSwappedLoadsAndStaleReviewNeverWin() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        let image = try SeattleDemo.tabletop(marked: false)
        let camera = try await RoomPhotoDraft.fromCamera(image)
        let flow = RoomPhotoSession(in: try h.guidedRoom)
        let first = try #require(flow.begin(.camera))
        #expect(flow.begin(.library) == nil)
        flow.reset(first)
        let second = try #require(flow.begin(.library))
        flow.receive(.success(camera), for: first)
        #expect(flow.phase == .reading(second, .library) && flow.draft == nil)
        flow.receive(.success(camera), for: second)
        #expect(flow.phase == .empty && flow.notice != nil && flow.draft == nil)
        let third = try #require(flow.begin(.camera))
        flow.receive(.failure(.unreadable), for: third)
        #expect(flow.notice == RoomPhotoIssue.unreadable.localizedDescription)
        let fourth = try #require(flow.begin(.camera))
        flow.receive(.success(camera), for: fourth)
        #expect(flow.phase == .review(camera.id) && flow.notice == nil)
        flow.reset(first)
        #expect(throws: GuidedIssue.changed) { try flow.requestSave(UUID(), owner: h.owner) }
        #expect(throws: GuidedIssue.changed) { try flow.requestSave(camera.id, owner: UUID()) }
        #expect(try flow.requestSave(camera.id, owner: h.owner).id == camera.id)
        #expect(throws: GuidedIssue.changed) { try flow.requestSave(camera.id, owner: h.owner) }
        flow.failed(first, error: GuidedIssue.changed)
        flow.reset(camera.id)
        #expect(flow.phase == .saving(camera.id))
        flow.failed(camera.id, error: GuidedIssue.missingKey)
        #expect(flow.phase == .review(camera.id) && flow.notice == GuidedIssue.missingKey.localizedDescription)
        flow.reset(camera.id)
        #expect(flow.phase == .empty && flow.draft == nil)
        let late = try #require(flow.begin(.camera))
        flow.close()
        flow.receive(.success(camera), for: late)
        #expect(flow.phase == .closed && flow.draft == nil && flow.begin(.camera) == nil)
        #expect(throws: GuidedIssue.changed) { try flow.requestSave(camera.id, owner: h.owner) }
        try h.noNewData(before)
    }

    @Test func B2646IdenticalStoredBytesAndAnOldBasisCannotAddAnotherCopy() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let draft = try await RoomPhotoDraft.fromCamera(SeattleDemo.tabletop(marked: false))
        let before = try h.guidedRoom
        let id = try await h.keep(draft, basis: before)
        await #expect(throws: GuidedIssue.changed) { try await h.keep(draft, basis: before) }
        await #expect(throws: RoomPhotoIssue.duplicate) { try await h.keep(draft) }
        #expect(try h.store.pendingBlobUploads().map(\.captureId) == [id])
        #expect(try h.guidedRoom.captures.map(\.id) == [id])
    }

    @Test func B2647WrongHouseholdLostKeyChangedRoomOrClosedMove() async throws {
        let h = try OfflineHouse()
        let other = try OfflineHouse()
        defer { h.close(); other.close() }
        let draft = try await RoomPhotoDraft.fromCamera(SeattleDemo.tabletop(marked: false))
        let initial = try h.guidedRoom
        try h.keys.delete(householdId: h.owner)
        await #expect(throws: GuidedIssue.missingKey) { try await h.keep(draft) }
        #expect(try h.keys.loadKey(householdId: h.owner) == nil)
        _ = try h.key
        await #expect(throws: GuidedIssue.changed) {
            try await other.store.saveRoomPhoto(
                draft, in: initial, files: h.files.captures, context: h.household.command())
        }
        try h.household.add("Bookcase")
        await #expect(throws: GuidedIssue.changed) { try await h.keep(draft, basis: initial) }
        let updated = try h.guidedRoom
        try h.household.act(.stage(.closed))
        await #expect(throws: GuidedIssue.changed) { try await h.keep(draft, basis: updated) }
        #expect(try h.guidedRoom.captures.isEmpty)
        #expect(try h.store.pendingBlobUploads().isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: h.folder.appendingPathComponent("CaptureBlobs").path).isEmpty)
    }

    @Test func B2648RollbackBeforeAndAfterTheFileIsWritten() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let db = try h.roomTestQueue
        let start = try Set(h.store.pendingEnvelopes().map(\.id))
        let draft = try await RoomPhotoDraft.fromCamera(SeattleDemo.tabletop(marked: false))
        for step in [
            "AFTER INSERT ON captures", "AFTER INSERT ON blobs",
            "AFTER DELETE ON guidedFiles WHEN EXISTS (SELECT 1 FROM captures)",
        ] {
            try await db.write { sql in
                try sql.execute(sql: "CREATE TRIGGER refuse_photo \(step) BEGIN SELECT RAISE(ABORT, 'Stop'); END;")
            }
            await #expect(throws: DatabaseError.self) { try await h.keep(draft) }
            try await db.write { sql in try sql.execute(sql: "DROP TRIGGER refuse_photo") }
            #expect(try await db.read { try GuidedFile.fetchCount($0) } == 0)
            try h.noNewData(start)
        }
        try await db.write { sql in
            try sql.execute(sql: """
                CREATE TRIGGER change_photo AFTER INSERT ON guidedFiles
                BEGIN UPDATE rooms SET name = 'Changed'; END;
                """)
        }
        await #expect(throws: GuidedIssue.changed) { try await h.keep(draft) }
        #expect(try h.guidedRoom.room.name == "Changed")
        try h.noNewData(start)
    }
}
#endif
