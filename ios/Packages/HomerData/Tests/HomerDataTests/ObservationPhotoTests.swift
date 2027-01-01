#if DEBUG
import Foundation
import GRDB
import ImageIO
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite(.serialized) struct ObservationPhotoTests {
    private func add(_ h: OfflineHouse, before: Bool = false, box: Bool = false) throws -> ConditionEdit {
        let household = h.household
        if box {
            let (_, created) = try BoxCommands.addBox(
                householdId: h.owner, homeId: household.board.move.originHomeId, roomId: household.roomID, number: 9,
                contentsSummary: nil, fragile: false, captureIds: [], itemIds: [], context: household.command())
            try h.store.append([created])
        } else {
            try household.add("Corner table")
        }
        try household.act(.stage(before ? .pickup : .delivery))
        let board = try household.board
        let line = try #require(Reconciliation(board).lines.first)
        var edit = ConditionEdit(ConditionReview(line, on: board))
        edit.select(before ? .beforeLoading : .damaged)
        edit.detail = "White mark on the right edge"
        return edit
    }

    private func prepare(_ h: OfflineHouse, _ edit: ConditionEdit, index: Int = 1, source: CaptureAddedSource = .camera)
        async throws -> PreparedObservation
    {
        let draft = try await ConditionDraftPhoto.prepare(h.sample(index).jpegData, source: source)
        let result = try PreparedObservation(
            edit, photo: draft, files: h.files.captures, context: h.household.command())
        guard case .unsaved(let id, let origin) = draft.source else { throw CountError.stale }
        #expect(id == result.media.frameID && origin == source)
        return result
    }

    private func names(_ h: OfflineHouse) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: h.folder.appendingPathComponent("CaptureBlobs").path)
    }
    private func uncommitted(_ h: OfflineHouse, _ before: Set<UUID>) throws {
        let cold = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        #expect(try Set(cold.store.pendingEnvelopes().map(\.id)) == before)
        #expect(try cold.store.pendingBlobUploads().isEmpty)
        let board = try #require(try cold.store.moveBoard(id: h.move))
        #expect(board.captures.isEmpty && board.observations.isEmpty)
        #expect(try names(h).isEmpty)
        #expect(board.boxes.allSatisfy { $0.custodyByPoint.isEmpty })
    }

    @Test(arguments: ["before", "loaded", "damaged"])
    func verifiedOnDiskForTheExactPointAndSelection(_ moment: String) async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        var edit = try add(h, before: moment != "damaged", box: true)
        if moment == "loaded" { edit.select(.loaded) }
        let source: CaptureAddedSource = moment == "damaged" ? .photoLibrary : .camera
        let bytes = try h.sample(2).jpegData
        let picked = try await ConditionDraftPhoto.prepare(bytes, source: source)
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        let dropped = try await prepare(h, edit, index: 6)
        try uncommitted(h, before)
        let context = h.household.command()
        try await h.store.confirmObservation(edit, photo: picked, files: h.files.captures, context: context)
        let cold = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        let board = try #require(try cold.store.moveBoard(id: h.move))
        let report = try #require(board.observations.first)
        let saved = try #require(board.captures.first)
        let line = try #require(Reconciliation(board).lines.first)
        let box = try #require(board.boxes.first)
        #expect(board.captures.count == 1 && board.observations.count == 1)
        #expect(report.value.captureId == saved.id && saved.source == source && saved.id != dropped.media.id)
        #expect(saved.custodyPoint == edit.status.point && saved.roomId == edit.review.line.roomId)
        #expect(saved.takenAt == report.occurredAt)
        #expect(report.value.detail == edit.detail && report.value.status == edit.status)
        #expect(try cold.store.pendingBlobUploads().map(\.captureId) == [saved.id])
        #expect(try names(h).count == 1)
        let ciphertext = try #require(try cold.captures.loadCiphertext(captureId: saved.id))
        let plaintext = try #require(try cold.captures.reviewedImage(saved))
        #expect(plaintext != ciphertext && bytes != ciphertext && !plaintext.isEmpty)
        let src = try #require(CGImageSourceCreateWithData(plaintext as CFData, nil))
        let details = try #require(CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any])
        #expect(details[kCGImagePropertyGPSDictionary] == nil)
        #expect(plaintext.range(of: Data("Fictional household".utf8)) == nil)
        let image = try await cold.captures.previewForReview(saved)
        #expect(image.image.width == 200 && image.image.height == 300)
        let queue = try h.roomTestQueue
        #expect(try await queue.read { try GuidedFile.fetchCount($0) } == 0)
        let uploads = try cold.store.pendingEnvelopes().filter { !before.contains($0.id) }
        #expect(uploads.count == (moment == "before" ? 2 : 3))
        switch moment {
        case "before":
            #expect(line.beforePhotoID == saved.id && line.loadingPhotoID == nil)
            #expect(box.custodyByPoint.isEmpty && !line.loaded)
        case "loaded":
            #expect(line.loadingPhotoID == saved.id && line.beforePhotoID == nil)
            #expect(box.hasReached(.loaded) && !line.received)
        default:
            #expect(line.deliveryPhotoID == saved.id && line.received)
            #expect(box.hasReached(.delivered) && board.openIncidents.count == 1)
        }
        let received = Date(timeIntervalSince1970: 1_900_000_800)
        try h.store.append(uploads.map { $0.withRecordedAt(received) })
        let later = try #require(try cold.store.moveBoard(id: h.move))
        #expect(later.observations.first?.recordedAt == received)
        #expect(try cold.captures.reviewedImage(saved) == plaintext)
        #expect(throws: CountError.stale) { try h.store.savePreparedObservation(dropped, files: h.files.captures) }
        #expect(try names(h).count == 1)
    }

    @Test func finalWriteFailuresRollBackPictureCheckUploadAndScan() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let edit = try add(h, box: true)
        let prepared = try await prepare(h, edit)
        let initial = try Set(h.store.pendingEnvelopes().map(\.id))
        let queue = try h.roomTestQueue
        for fail in [
            "AFTER INSERT ON captures",
            "AFTER INSERT ON blobs",
            "AFTER INSERT ON events WHEN NEW.type='move.condition_recorded'",
            "AFTER INSERT ON events WHEN NEW.type='box.custody_recorded'",
            "AFTER DELETE ON guidedFiles WHEN EXISTS(SELECT 1 FROM captures)",
        ] {
            try await queue.write { db in
                try db.execute(sql: "CREATE TRIGGER fail_check \(fail) BEGIN SELECT RAISE(ABORT,'stop'); END;")
            }
            #expect(throws: DatabaseError.self) {
                try h.store.savePreparedObservation(prepared, files: h.files.captures)
            }
            try await queue.write { db in try db.execute(sql: "DROP TRIGGER fail_check") }
            #expect(try await queue.read { try GuidedFile.fetchCount($0) } == 0)
            try uncommitted(h, initial)
        }
        try h.store.savePreparedObservation(prepared, files: h.files.captures)
        let saved = try h.household.board
        #expect(saved.captures.map(\.id) == [prepared.media.id])
        #expect(saved.observations.first?.value.captureId == prepared.media.id)
        #expect(saved.boxes.first?.hasReached(.delivered) == true)
        #expect(try h.files.captures.loadCiphertext(captureId: prepared.media.id) == prepared.media.bytes)
    }

    @Test func recoveryFindsOnlyItsOwnUncommittedPhoto() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let edit = try add(h)
        let first = try await prepare(h, edit, index: 1)
        let vacant = try await prepare(h, edit, index: 2)
        let replaced = try await prepare(h, edit, index: 3)
        let unrelated = UUID()
        let queue = try h.roomTestQueue
        try await queue.write { db in
            for request in [first, vacant, replaced] {
                try GuidedFile(request.media).reserve(in: h.files.captures, db: db)
            }
        }
        // Simulate termination just before the upload, event and journal
        // deletion commit. One path has since been occupied by other data.
        let independent = Data("Synthetic prior encrypted bytes".utf8)
        try h.files.captures.saveDownloadedCiphertext(first.media.bytes, captureId: first.media.id)
        try h.files.captures.saveDownloadedCiphertext(independent, captureId: replaced.media.id)
        try h.files.captures.saveDownloadedCiphertext(independent, captureId: unrelated)
        let cold = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        #expect(try cold.captures.loadCiphertext(captureId: first.media.id) == nil)
        #expect(try cold.captures.loadCiphertext(captureId: vacant.media.id) == nil)
        #expect(try cold.captures.loadCiphertext(captureId: replaced.media.id) == independent)
        #expect(try cold.captures.loadCiphertext(captureId: unrelated) == independent)
        #expect(try cold.store.pendingBlobUploads().isEmpty)
        #expect(try await queue.read { try GuidedFile.fetchCount($0) } == 0)
        #expect(throws: CountError.stale) { try cold.store.savePreparedObservation(replaced, files: cold.captures) }
        #expect(try cold.captures.loadCiphertext(captureId: replaced.media.id) == independent)
        try cold.store.savePreparedObservation(first, files: cold.captures)
        // A committed record owns its bytes even with a leftover marker.
        try await queue.write { try GuidedFile(first.media).insert($0) }
        let again = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        #expect(try again.captures.loadCiphertext(captureId: first.media.id) == first.media.bytes)
        #expect(try again.store.pendingBlobUploads().map(\.captureId) == [first.media.id])
        #expect(try await queue.read { try GuidedFile.fetchCount($0) } == 0)
    }

    @Test func selectionWithoutAKeyAndCancellationHaveANoteOnlyExit() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let edit = try add(h)
        let initial = try Set(h.store.pendingEnvelopes().map(\.id))
        await #expect(throws: PhotoReviewError.unreadable) {
            try await ConditionDraftPhoto.prepare(Data([0, 1, 2]), source: .photoLibrary)
        }
        let draft = try await ConditionDraftPhoto.prepare(h.sample(2).jpegData, source: .photoLibrary)
        await #expect(throws: PhotoReviewError.locked) {
            try await h.store.confirmObservation(
                edit, photo: draft, files: h.files.captures, context: h.household.command())
        }
        try uncommitted(h, initial)
        _ = try h.key
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await h.store.confirmObservation(
                edit, photo: draft, files: h.files.captures, context: h.household.command())
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        try uncommitted(h, initial)
        try h.store.saveObservation(edit, context: h.household.command())
        let saved = try h.household.board
        #expect(saved.captures.isEmpty && saved.observations.count == 1)
        #expect(saved.observations.first?.value.detail == edit.detail)
    }

    @Test func cancellationAfterReservationAndRacingReportsNeverClaimAFile() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let edit = try add(h)
        let initial = try Set(h.store.pendingEnvelopes().map(\.id))
        let prepared = try await prepare(h, edit)
        let queue = try h.roomTestQueue
        let task = Task {
            try h.store.withPhotoReservation(prepared.media, files: h.files.captures) { _ in
            } save: {
                let held = try queue.read { try GuidedFile.fetchCount($0) }
                #expect(held == 1)
                withUnsafeCurrentTask { $0?.cancel() }
                try Task.checkCancellation()
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try await queue.read { try GuidedFile.fetchCount($0) } == 0)
        try uncommitted(h, initial)
        let later = try h.household.act(
            .condition(edit.review.id, .item, .damaged, detail: "A different note", capture: nil))
        #expect(throws: CountError.stale) {
            try h.store.savePreparedObservation(prepared, files: h.files.captures)
        }
        #expect(try h.household.board.observations.map(\.id) == [later])
        #expect(try h.store.pendingBlobUploads().isEmpty)
        #expect(try names(h).isEmpty)
        #expect(try await queue.read { try GuidedFile.fetchCount($0) } == 0)
    }

    @Test func deletedPhotoAndUploadCannotBeClaimedEvenWithFreshReport() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let edit = try add(h)
        let prepared = try await prepare(h, edit)
        let id = prepared.media.id
        try h.store.append(Commands.deleteCapture(householdId: h.owner, captureId: id, context: h.household.command()))
        #expect(try h.store.isCaptureTombstoned(captureId: id))
        let old = try Set(h.store.pendingEnvelopes().map(\.id))
        let removed = try h.store.pendingBlobDeletions()
        #expect(throws: CountError.stale) { try h.store.savePreparedObservation(prepared, files: h.files.captures) }
        try uncommitted(h, old)
        #expect(try h.store.pendingBlobDeletions() == removed)
        let replacement = try await prepare(h, edit, index: 7)
        try h.store.savePreparedObservation(replacement, files: h.files.captures)
        #expect(try h.store.pendingBlobUploads().map(\.captureId) == [replacement.media.id])
        #expect(try h.store.pendingBlobDeletions() == removed)
    }

    @Test(arguments: ["lost", "different", "conflict"])
    func aKeyChangeDuringPreparationCannotLeaveUnreadableEvidence(_ failure: String) async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let original = try h.key
        let edit = try add(h)
        let picture = try await prepare(h, edit)
        let keys = InMemoryHouseholdKeyStore()
        let other = try keys.keyCreatingIfNeeded(householdId: h.owner)
        let baseline = try Set(h.store.pendingEnvelopes().map(\.id))
        switch failure {
        case "lost": try h.keys.delete(householdId: h.owner)
        case "different":
            try h.keys.delete(householdId: h.owner)
            try h.keys.store(other, householdId: h.owner)
        default:
            #expect(throws: HouseholdKeyConflict.self) { try h.keys.store(other, householdId: h.owner) }
        }
        #expect(throws: PhotoReviewError.locked) {
            try h.store.savePreparedObservation(picture, files: h.files.captures)
        }
        try uncommitted(h, baseline)
        try h.keys.delete(householdId: h.owner)
        try h.keys.store(original, householdId: h.owner)
        try h.store.savePreparedObservation(picture, files: h.files.captures)
        let record = try #require(try h.household.board.captures.first)
        #expect(try h.files.captures.reviewedImage(record) != nil)
    }

    @Test func theSameReadBackRuleProtectsAWalkthrough() throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let view = try h.guided()
        let initial = try Set(h.store.pendingEnvelopes().map(\.id))
        let batch = try h.store.prepareGuided(
            view, choosing: view.inventory.preview(.batch), files: h.files.captures, context: h.household.command())
        #expect(!batch.media.isEmpty)
        try h.keys.delete(householdId: h.owner)
        let queue = try h.roomTestQueue
        #expect(throws: GuidedIssue.missingKey) { try batch.save(files: h.files.captures, queue: queue) }
        try uncommitted(h, initial)
        #expect(try h.household.board.items.isEmpty)
        #expect(try queue.read { try GuidedFile.fetchCount($0) } == 0)
    }
}
#endif
