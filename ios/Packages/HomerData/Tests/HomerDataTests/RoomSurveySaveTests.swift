#if DEBUG
import CryptoKit
import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

private extension OfflineHouse {
    func scan(
        _ survey: RoomSurvey, basis: WalkthroughRoom? = nil, context: CommandContext? = nil
    ) async throws -> InventoryProposal {
        try await store.saveRoomSurvey(
            survey, in: basis ?? guidedRoom, files: files.captures, context: context ?? household.command())
    }

    func read(_ capture: CaptureProjection) async throws -> RoomPlanSummary {
        try await store.readRoomSurvey(
            capture, room: guidedRoom.room, moveID: move, files: files.captures)
    }
}

@Suite struct RoomSurveySaveTests {
    var draft: RoomSurvey {
        func object(_ name: String) -> CapturedRoomMirror.Object {
            .init(category: name, widthM: 1, lengthM: 0.6, heightM: 0.85, confidence: .high)
        }
        var selection = RoomSurvey(
            .init(
                floor: .init(widthM: 3.5, lengthM: 7.2), surfaces: [.init(kind: .door, widthM: 1, heightM: 2)],
                objects: ["chair", "chair", "stairs", "refrigerator", "not-a-real-name"].map(object)))
        selection.select(0, included: false)
        return selection
    }

    @Test func B2524ToB2533OfflineRestartReviewAndSecondScan() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        _ = try h.store.setOnlinePaused(true, from: h.store.onlineSettings())
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        let selection = draft
        let basis = try h.store.roomSurveyBasis(h.guidedRoom.room, moveID: h.move)
        try h.noNewData(before)
        let proposal = try await h.scan(selection, basis: basis)
        let restart = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        let after = try restart.store.walkthroughRoom(basis.room, moveID: h.move)
        #expect(after.items.isEmpty && after.reviews.map(\.id) == [proposal.id])
        #expect(try restart.store.pendingEnvelopes().count == before.count + 1)
        let capture = try #require(after.measured)
        #expect(capture.source == .roomplanScan && capture.custodyPoint == .survey && capture.moveId == h.move)
        #expect(capture.widthPx == nil && capture.heightPx == nil && capture.id == proposal.roomPlanCaptureId)
        #expect(try restart.store.pendingBlobUploads().map(\.captureId) == [capture.id])
        let raw = try #require(try restart.captures.reviewedCapture(capture))
        let sealed = try #require(try restart.captures.loadCiphertext(captureId: capture.id))
        #expect(raw != sealed && sealed.range(of: raw) == nil)
        #expect(try restart.captures.reviewedImage(capture) == nil)
        let text = String(decoding: raw, as: UTF8.self)
        for excluded in ["refrigerator", "stairs", "not-a-real-name", "door", "mesh", "transform", "jpeg", "floor"] {
            #expect(!text.contains(excluded))
        }
        let saved = try await restart.store.readRoomSurvey(
            capture, room: after.room, moveID: after.moveID, files: restart.captures)
        #expect(saved == selection.chosenSummary)
        #expect(saved.objects.map(\.category) == [.chair])
        #expect(try after.start(.init(), files: restart.captures).roomPlanSummary == nil)
        #expect(try after.start(.init(measurement: true), files: restart.captures).roomPlanSummary == saved)
        let review = try after.stored(proposal.id)
        let line = try #require(review.lines.first)
        #expect(review.lines.count == 1 && line.ready && !line.photoSaved)
        #expect(line.candidate.sourceCaptureId == capture.id && line.candidate.status == .pending)
        let accepted = try review.choose(.confirm([line.id]), context: h.household.command())
        try restart.store.saveReview(
            accepted.proposal, replacing: accepted.original, committing: accepted.events, in: after)
        #expect(try h.guidedRoom.items.map(\.label) == ["Chair"])
        var next = selection
        next.keepLayout(true)
        let second = try await h.scan(next)
        let latest = try h.guidedRoom
        #expect(latest.reviews.count == 2 && latest.items.count == 1)
        #expect(try latest.stored(second.id).together.isEmpty)
        #expect(try latest.stored(proposal.id).confirmed.count == 1)
        #expect(try await h.read(capture) == saved)
        let other = try #require(latest.measured)
        #expect(other.id == second.roomPlanCaptureId && other.id != capture.id)
        #expect(try await h.read(other) == next.chosenSummary)
    }

    @Test func B2949StartEmptyThenOnlyTheChosenChairSurvivesRestart() async throws {
        let home = try OfflineHouse()
        defer { home.close() }
        _ = try home.key
        let before = try Set(home.store.pendingEnvelopes().map(\.id))
        let basis = try home.store.roomSurveyBasis(home.guidedRoom.room, moveID: home.move)
        let chairs: [CapturedRoomMirror.Object] = (0..<64).map { id in
            .init(category: "chair", widthM: id == 62 ? 0.76 : 0.45, lengthM: 0.6, heightM: 1, confidence: .high)
        }
        let staged = CapturedRoomMirror(
            floor: .init(widthM: 6, lengthM: 7), surfaces: [.init(kind: .door, widthM: 1, heightM: 2)],
            objects: chairs)
        var flow = RoomScanFlow()
        flow.begin()
        let token = flow.attempt
        flow.permission(nil, for: token, active: true)
        flow.finish()
        flow.receive(.success(staged), for: token)
        flow.keepLayout(true, for: token)
        let all = try #require(flow.choices)
        #expect(all.ids.count == 64 && all.layout)
        flow.clear(all)
        flow.undoClear(all)
        #expect(flow.choices == all)
        flow.clear(all)
        flow.select(62, included: true, for: token)
        flow.undoClear(all)
        flow.requestSave(all)
        #expect(flow.phase == .choosing && flow.cleared == nil)
        try home.noNewData(before)
        let current = try #require(flow.choices)
        flow.requestSave(current)
        #expect(flow.phase == .saving)
        let choice = try #require(flow.survey)
        let proposal = try await home.scan(choice, basis: basis)
        flow.close()
        let restart = try HouseholdStorage(root: home.folder, keyStore: home.keys)
        let after = try restart.store.walkthroughRoom(basis.room, moveID: home.move)
        let capture = try #require(after.measured)
        #expect(after.items.isEmpty && after.reviews.map(\.id) == [proposal.id])
        #expect(try after.stored(proposal.id).lines.count == 1)
        let saved = try await restart.store.readRoomSurvey(
            capture, room: after.room, moveID: after.moveID, files: restart.captures)
        #expect(saved.objects == [choice.lines[62].object])
        #expect(saved.objects.first != choice.lines.first?.object)
        #expect(saved.dimensions == nil && saved.surfaces.isEmpty)
        #expect(try restart.store.pendingBlobUploads().map(\.captureId) == [capture.id])
        let plain = try #require(try restart.captures.reviewedCapture(capture))
        let encrypted = try #require(try restart.captures.loadCiphertext(captureId: capture.id))
        #expect(encrypted.range(of: plain) == nil)
    }

    @Test func B2526RollbackBeforeAndAfterPublishingThenRetry() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        let db = try h.roomTestQueue
        let choice = draft
        let context = h.household.command()
        for step in [
            "AFTER INSERT ON captures", "AFTER INSERT ON blobs", "AFTER INSERT ON inventory_proposals",
            "AFTER DELETE ON guidedFiles WHEN EXISTS (SELECT 1 FROM inventory_proposals)",
        ] {
            try await db.write { sql in
                try sql.execute(sql: "CREATE TRIGGER refuse_survey \(step) BEGIN SELECT RAISE(ABORT, 'Stop'); END;")
            }
            await #expect(throws: DatabaseError.self) { try await h.scan(choice, context: context) }
            try await db.write { sql in try sql.execute(sql: "DROP TRIGGER refuse_survey") }
            #expect(try await db.read { try GuidedFile.fetchCount($0) } == 0)
            try h.noNewData(before)
        }
        _ = try await h.scan(choice, context: context)
        #expect(try h.guidedRoom.reviews.count == 1)
    }

    @Test func B2526RecoverAnInterruptedWriterWithoutDeletingAStranger() throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let files = h.files.captures
        let write = try RoomSurveyWrite(draft, in: h.guidedRoom, files: files, context: h.household.command())
        let blob = write.media
        let other = try RoomSurveyWrite(draft, in: h.guidedRoom, files: files, context: h.household.command()).media
        try h.roomTestQueue.write { db in
            try GuidedFile(blob).reserve(in: files, db: db)
            try GuidedFile(other).reserve(in: files, db: db)
        }
        try blob.bytes.write(to: files.fileURL(captureId: blob.id))
        let unrelated = Data("unrelated".utf8)
        try unrelated.write(to: files.fileURL(captureId: other.id))
        let reload = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        #expect(try reload.captures.loadCiphertext(captureId: blob.id) == nil)
        #expect(try reload.captures.loadCiphertext(captureId: other.id) == unrelated)
        #expect(try reload.store.pendingBlobUploads().isEmpty)
        #expect(try h.guidedRoom.reviews.isEmpty)
    }

    @Test func B2527DifferentHouseholdOrChangedRoomOrClosedMove() async throws {
        let h = try OfflineHouse()
        let other = try OfflineHouse()
        defer { h.close(); other.close() }
        _ = try h.key
        let original = try h.guidedRoom
        let before = try Set(other.store.pendingEnvelopes().map(\.id))
        let selection = draft
        await #expect(throws: GuidedIssue.changed) {
            try await other.store.saveRoomSurvey(
                selection, in: original, files: h.files.captures, context: h.household.command())
        }
        try other.noNewData(before)
        try h.household.add("Bookcase")
        await #expect(throws: GuidedIssue.changed) { try await h.scan(selection, basis: original) }
        let current = try h.guidedRoom
        try h.household.act(.stage(.closed))
        #expect(throws: GuidedIssue.changed) { try h.store.roomSurveyBasis(current.room, moveID: h.move) }
        await #expect(throws: GuidedIssue.changed) { try await h.scan(selection, basis: current) }
        #expect(try h.store.captures(roomId: original.room.id).isEmpty)
        #expect(try h.store.pendingBlobUploads().isEmpty)
    }

    @Test func B2527AChangeBetweenReservationAndPublishCancelsTheSave() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let db = try h.roomTestQueue
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        let selection = draft
        // The name change commits in the reservation transaction. The
        // final validation must see it even if the first check succeeded.
        try await db.write { sql in
            try sql.execute(sql: """
                CREATE TRIGGER revise_room AFTER INSERT ON guidedFiles
                BEGIN UPDATE rooms SET name = 'Changed'; END;
                """)
        }
        await #expect(throws: GuidedIssue.changed) { try await h.scan(selection) }
        #expect(try h.guidedRoom.room.name == "Changed")
        try h.noNewData(before)
    }

    @Test func B2528NoKeyCreationOrEmptySave() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        try h.keys.delete(householdId: h.owner)
        let selection = draft
        await #expect(throws: GuidedIssue.missingKey) { try await h.scan(selection) }
        #expect(try h.keys.loadKey(householdId: h.owner) == nil)
        _ = try h.key
        var empty = selection
        empty.select(1, included: false)
        await #expect(throws: GuidedIssue.selection) { try await h.scan(empty) }
        #expect(throws: HouseholdKeyConflict.self) {
            try h.keys.store(SymmetricKey(size: .bits256), householdId: h.owner)
        }
        await #expect(throws: GuidedIssue.keyConflict) { try await h.scan(selection) }
        try h.noNewData(before)
    }

    @Test func B2529RepeatAndFileCollisionPreserveTheFirstResult() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let choice = draft
        let cmd = h.household.command()
        let first = try await h.scan(choice, context: cmd)
        let capture = try #require(h.guidedRoom.measured)
        let bytes = try #require(try h.files.captures.loadCiphertext(captureId: capture.id))
        await #expect(throws: GuidedIssue.changed) { try await h.scan(choice, context: cmd) }
        let second = h.household.command()
        let url = h.files.captures.fileURL(captureId: DeterministicID.derive(from: second.commandId, index: 0))
        let other = Data("earlier file".utf8)
        try other.write(to: url)
        await #expect(throws: GuidedIssue.changed) { try await h.scan(choice, context: second) }
        #expect(try Data(contentsOf: url) == other)
        #expect(try h.files.captures.loadCiphertext(captureId: capture.id) == bytes)
        #expect(try h.guidedRoom.reviews.map(\.id) == [first.id])
        #expect(try h.store.pendingBlobUploads().map(\.captureId) == [capture.id])
    }

    @Test func B2532MissingOrMismatchedEvidenceIsUnavailable() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        _ = try await h.scan(draft)
        let saved = try #require(h.guidedRoom.measured)
        let room = try h.guidedRoom.room
        await #expect(throws: GuidedIssue.changed) {
            try await h.store.readRoomSurvey(saved, room: room, moveID: UUID(), files: h.files.captures)
        }
        try h.files.captures.purgeLocalFile(captureId: saved.id)
        await #expect(throws: GuidedIssue.measurement) { try await h.read(saved) }
        let status = try h.guidedRoom
        #expect(throws: GuidedIssue.measurement) {
            try status.start(.init(measurement: true), files: h.files.captures)
        }
        #expect(try status.start(.init(), files: h.files.captures).roomPlanSummary == nil)
    }

    @Test func B2533WarnAfterRemovingAMeasuredItemAndKeepRecognitionOptional() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let photo = try h.household.capture(Data([0, 1, 2]), point: .survey)
        let p = try await h.scan(draft)
        let before = try h.guidedRoom
        #expect(!before.measurementHasRemovedItems)
        #expect(p.totalCapturesInRoom == 1)
        let source = try #require(p.roomPlanCaptureId)
        #expect(before.roomSurvey(id: source)?.id == source)
        #expect(before.roomSurvey(id: photo) == nil)
        let review = try before.stored(p.id)
        let line = try #require(review.lines.first)
        let decision = try review.choose(.confirm([line.id]), context: h.household.command())
        try h.store.saveReview(decision.proposal, replacing: decision.original, committing: decision.events, in: before)
        let snapshot = try h.store.scanReview(room: before.room, moveID: h.move)
        let permission = try snapshot.choose([photo], includeMeasurement: true)
        let item = try #require(h.guidedRoom.items.first)
        let removal = try h.store.reviewRemoval(of: item)
        try h.store.removeItem(removal, including: [], context: h.household.command())
        let now = try h.guidedRoom
        #expect(now.items.isEmpty && now.measurementHasRemovedItems)
        #expect(now.measured?.id == source)
        #expect(try now.start(.init(), files: h.files.captures).roomPlanSummary == nil)
        #expect(throws: MoveInputError.reference) { try h.store.checkScan(permission) }
        let fresh = try h.store.scanReview(room: before.room, moveID: h.move)
        #expect(fresh.sensitive.contains(source))
        #expect(try fresh.choose([photo], includeMeasurement: false).measured == nil)
        let next = try await h.scan(draft)
        let after = try h.guidedRoom
        #expect(!after.measurementHasRemovedItems)
        #expect(try after.stored(next.id).together.count == 1)
    }
}
#endif
