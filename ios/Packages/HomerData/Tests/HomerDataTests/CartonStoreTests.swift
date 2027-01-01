#if DEBUG
import Foundation
import GRDB
import HomerContracts
import HomerDomain
import ImageIO
import Testing

@testable import HomerData

extension OfflineHouse {
    /// One selected line, a real inventory outside this carton and a
    /// resident's private previous text which must not go to recognition.
    func carton(number: Int = 8, shared: Bool = false) throws -> BoxPackingSession {
        let h = household
        try h.add("6 x Mugs\nDesk lamp")
        let mugs = try #require(try h.board.items.first(where: { $0.quantity == 6 }))
        let (id, event) = try BoxCommands.addBox(
            householdId: owner, homeId: h.board.move.originHomeId, roomId: h.roomID,
            number: number, contentsSummary: "My private note", fragile: false, captureIds: [], itemIds: [mugs.id],
            context: h.command())
        try store.appendNative([event])
        return try BoxPackingSession(board: h.board, boxID: id).camera(includingPlan: shared)
    }

    func cameraGrant(_ session: BoxPackingSession) throws -> OnlinePermit {
        try store.authorizeOnline(.carton(session), householdID: owner, moveID: move)
    }
}

func cartonOutput(
    _ step: PreparedBoxStep,
    loose: [String] = [], count: Int? = nil, tips: [String] = [], questions: [BoxPackingQuestion] = [],
    fullness: BoxPackingStatusFullness? = nil, cost: Int = 366
) -> BoxContentsStepResponse {
    let number = step.value.boxNumber
    var seen = [BoxObservation]()
    if let count, let item = step.value.planned.first {
        seen.append(
            .init(
                boxNumber: number, frameIndex: 0, itemRef: item.ref, label: item.label, quantity: count,
                confidence: 0.74))
    }
    for name in loose {
        seen.append(.init(boxNumber: number, frameIndex: 0, itemRef: nil, label: name, quantity: 1, confidence: 0.85))
    }
    let status = fullness.map { BoxPackingStatus(boxNumber: number, frameIndex: 0, fullness: $0, estimatedWeight: nil) }
    return .init(
        output: .init(recordContents: seen, guides: tips, questions: questions, notes: [], boxStatus: status),
        verification: .init(rejectedCount: 0, warnings: []),
        attempts: [
            .init(
                task: "box_contents_step", taskVersion: "2", adapter: "fake", model: "model-a",
                inputTokens: 220, outputTokens: 18, costMicroUsd: cost, latencyMs: 35, outcome: .valid)
        ])
}

@Suite(.serialized) struct CartonStoreTests {
    private func add(
        _ h: OfflineHouse, to session: inout BoxPackingSession, runID: UUID = UUID(), loose: [String] = [],
        count: Int? = nil, tips: [String] = [], cost: Int = 366
    ) throws -> CartonFrame {
        let photo = try h.sample(session.stepIndex + 1)
        let step = try PreparedBoxStep(session: session, frames: [(photo.id, photo.jpegData)])
        let output = cartonOutput(step, loose: loose, count: count, tips: tips, cost: cost)
        try session.apply(
            output, sessionID: step.sessionID, step: step.value.stepIndex, frameIDs: step.frameIDs, runID: runID)
        return try CartonFrame(step, takenAt: photo.takenAt)
    }

    private func cleared(_ h: OfflineHouse, events: Set<UUID>, box: BoxProjection) throws {
        let reopen = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        #expect(try Set(reopen.store.pendingEnvelopes().map(\.id)) == events)
        #expect(try reopen.store.moveBoard(id: h.move)?.boxes == [box])
        #expect(try reopen.store.pendingBlobUploads().isEmpty)
        #expect(try reopen.store.captures(roomId: h.household.roomID).isEmpty)
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: h.folder.appendingPathComponent("CaptureBlobs").path)
                .isEmpty)
    }

    @Test func onlyChosenChecksAndExactPictureSurviveWriteFailuresAndRelaunch() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        var session = try h.carton(shared: true)
        let events = try Set(h.store.pendingEnvelopes().map(\.id))
        let runA = UUID()
        let runB = UUID()
        let runC = UUID()
        let picture = try add(h, to: &session, runID: runA, loose: ["Towel"], count: 4)
        _ = try add(h, to: &session, tips: ["Check padding."], cost: 110)
        _ = try add(h, to: &session, runID: runB, loose: ["Tea cloth"], cost: 41)
        _ = try add(h, to: &session, runID: runC, loose: ["Do not keep"], cost: 42)
        var choice = session.startReview()
        choice.extra = ""
        choice.looseIDs = Set(session.descriptionChoices.prefix(3).map(\.id))
        #expect(session.contributingChecks(choice).map(\.runID) == [runA, runB])
        let edit = BoxContentsEdit(session, choices: choice, reviewedWarnings: true, frameID: picture.sourceFrameID)
        try cleared(h, events: events, box: session.box)
        let queue = try h.roomTestQueue
        let context = h.household.command()
        for phase in [
            "AFTER INSERT ON events WHEN NEW.type = 'task.run_recorded'",
            "AFTER INSERT ON captures",
            "AFTER DELETE ON guidedFiles WHEN EXISTS (SELECT 1 FROM events WHERE type='task.run_recorded')",
        ] {
            try await queue.write { db in
                try db.execute(sql: "CREATE TRIGGER pause_pack \(phase) BEGIN SELECT RAISE(ABORT,'Stop'); END;")
            }
            await #expect(throws: DatabaseError.self) {
                try await h.store.confirmCarton(edit, photo: picture, files: h.files.captures, context: context)
            }
            try await queue.write { db in try db.execute(sql: "DROP TRIGGER pause_pack") }
            #expect(try await queue.read { try GuidedFile.fetchCount($0) } == 0)
            try cleared(h, events: events, box: session.box)
        }
        try await h.store.confirmCarton(edit, photo: picture, files: h.files.captures, context: context)
        let restart = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        let board = try #require(try restart.store.moveBoard(id: h.move))
        let carton = try #require(board.boxes.first)
        #expect(carton.itemIds.isEmpty && carton.contentsSummary == session.label(choice))
        #expect(carton.contentsSummary?.contains("4 ×") == true)
        #expect(board.items.count == 2 && board.items.contains { $0.quantity == 6 })
        #expect(!carton.hasReached(.packed) && !carton.hasReached(.loaded))
        let image = try #require(board.captures.first)
        #expect(board.captures.count == 1 && carton.captureIds == [image.id] && image.custodyPoint == .other)
        #expect(image.takenAt == picture.takenAt && image.roomId == h.household.roomID)
        #expect(try restart.store.pendingBlobUploads().map(\.captureId) == [image.id])
        let encrypted = try #require(try restart.captures.loadCiphertext(captureId: image.id))
        let clear = try #require(try restart.captures.decryptedImageData(householdId: h.owner, captureId: image.id))
        #expect(clear != encrypted)
        let source = try #require(CGImageSourceCreateWithData(clear as CFData, nil))
        let metadata = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        #expect(metadata?[kCGImagePropertyGPSDictionary] == nil)
        let delta = try restart.store.pendingEnvelopes().filter { !events.contains($0.id) }
        let reports = delta.compactMap { entry -> TaskRunRecorded? in
            if case .taskRunRecorded(let report) = entry.event { return report }
            return nil
        }
        #expect(reports.count == 2 && Set(reports.map(\.runId)) == [runA, runB])
        #expect(reports.flatMap(\.attempts).reduce(0) { $0 + $1.costMicroUsd } == 407)
        #expect(reports.allSatisfy { $0.moveId == h.move && $0.documentId == nil && $0.task == "box_contents_step" })
        let facts = try #require(
            delta.first(where: {
                if case .boxContentsRecorded = $0.event { return true }
                return false
            }))
        let labels = facts.provenance.filter { $0.extractor.kind == .model }
        #expect(
            labels.filter {
                $0.extractor.runId == runA && $0.source.kind == .capture && $0.source.id == image.id.uuidString
            }.count == 2)
        #expect(labels.filter { $0.extractor.runId == runB && $0.source.kind == .derived }.count == 1)
        let wire = String(decoding: try HomerJSON.encoder.encode(delta), as: UTF8.self)
        #expect(!wire.contains("Do not keep") && !wire.contains("Check padding.") && !wire.contains(runC.uuidString))
        #expect(!wire.contains(picture.id.uuidString))
    }

    @Test func aViewIsBoundToOneCheckAndOnePassEvenIfAnIDIsReused() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let opening = try h.carton()
        var current = opening
        _ = try add(h, to: &current, loose: ["Paper plates"])
        let picture = try add(h, to: &current, loose: ["Dish towels"])
        let events = try Set(h.store.pendingEnvelopes().map(\.id))
        var choice = current.startReview()
        choice.looseIDs = Set(current.descriptionChoices.map(\.id))
        let edit = BoxContentsEdit(current, choices: choice, reviewedWarnings: true, frameID: picture.id)
        let otherPass = try opening.camera(includingPlan: false)
        #expect(otherPass.id != opening.id)
        for session in [opening, otherPass] {
            let earlier = try PreparedBoxStep(session: session, frames: [(picture.id, picture.data)])
            let swapped = try CartonFrame(earlier, takenAt: picture.takenAt)
            #expect(!swapped.matches(current))
            await #expect(throws: BoxReviewError.photo) {
                try await h.store.confirmCarton(
                    edit, photo: swapped, files: h.files.captures, context: h.household.command())
            }
        }
        #expect(picture.matches(current))
        await #expect(throws: CaptureBlobStore.Error.householdKeyUnavailable) {
            try await h.store.confirmCarton(
                edit, photo: picture, files: h.files.captures, context: h.household.command())
        }
        #expect(try h.keys.loadKey(householdId: h.owner) == nil)
        try cleared(h, events: events, box: current.box)
        let manual = BoxContentsEdit(current, choices: choice, reviewedWarnings: true)
        try await h.store.confirmCarton(manual, photo: nil, files: h.files.captures, context: h.household.command())
        #expect(try h.household.board.boxes.first?.contentsSummary == current.label(choice))
        #expect(try h.store.pendingBlobUploads().isEmpty)
    }

    @Test func aRetryCannotChargeTheSameCheckAgainEvenIfTheLabelDidNotChange() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let opening = try h.carton(shared: true)
        var choice = opening.startReview()
        choice.itemIDs = opening.plannedIDs
        choice.extra = ""
        let plan = BoxContentsEdit(opening, choices: choice, reviewedWarnings: true)
        try h.store.saveBoxContents(plan, context: h.household.command())
        var current = try BoxPackingSession(board: h.household.board, boxID: opening.box.id)
            .camera(includingPlan: true)
        _ = try add(h, to: &current, count: 6)
        let exact = BoxContentsEdit(current, choices: choice, reviewedWarnings: true)
        #expect(current.box.contentsSummary == current.label(choice))
        let first = h.household.command()
        let retry = h.household.command()
        let records = try exact.checkEvents(context: first)
        #expect(records.count == 1)
        #expect(try exact.checkEvents(context: retry).map(\.id) == records.map(\.id))
        try h.store.saveBoxContents(exact, context: first)
        let saved = try Set(h.store.pendingEnvelopes().map(\.id))
        #expect(saved.contains(records[0].id))
        // The projection alone would still pass a staleness check.
        try current.validate(h.household.board, selection: choice)
        #expect(throws: BoxReviewError.stale) { try h.store.saveBoxContents(exact, context: retry) }
        #expect(try Set(h.store.pendingEnvelopes().map(\.id)) == saved)
    }

    @Test func localRecordsPhotoIsNeverCitedAsAnOnlineSightedFrame() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        var session = try h.carton(shared: true)
        let seen = try add(h, to: &session, count: 6)
        let raw = try h.sample(7)
        let local = CartonFrame(recordsPhoto: raw.jpegData, takenAt: raw.takenAt)
        var choice = session.startReview()
        choice.itemIDs = session.plannedIDs
        let wrong = BoxContentsEdit(session, choices: choice, reviewedWarnings: true, frameID: seen.id)
        let omitted = BoxContentsEdit(session, choices: choice, reviewedWarnings: true)
        await #expect(throws: BoxReviewError.photo) {
            try await h.store.confirmCarton(
                wrong, photo: local, files: h.files.captures, context: h.household.command())
        }
        await #expect(throws: BoxReviewError.photo) {
            try await h.store.confirmCarton(
                omitted, photo: seen, files: h.files.captures, context: h.household.command())
        }
        await #expect(throws: BoxReviewError.photo) {
            try await h.store.confirmCarton(wrong, photo: nil, files: h.files.captures, context: h.household.command())
        }
        try await h.store.confirmCarton(omitted, photo: local, files: h.files.captures, context: h.household.command())
        let saved = try #require(try h.household.board.captures.first)
        #expect(saved.takenAt == raw.takenAt)
        let recorded = try h.store.pendingEnvelopes().filter {
            if case .boxContentsRecorded = $0.event { return true }
            return false
        }
        let labels = recorded.flatMap(\.provenance).filter { $0.extractor.kind == .model }
        #expect(labels.count == 1 && labels.first?.source.kind == .derived)
    }
}
#endif
