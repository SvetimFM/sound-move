import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

private struct LocalCopy: Sendable {
    let root: URL
    let keys: InMemoryHouseholdKeyStore
    let pictures: CaptureBlobStore
    let documents: DocumentBlobStore
    let home: SeattleTestMove
    let media: EventEnvelope
    let paper: EventEnvelope
    let bytes = Data("A household copy".utf8)

    init() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        root = folder
        let key = InMemoryHouseholdKeyStore()
        keys = key
        pictures = try CaptureBlobStore(directory: folder.appendingPathComponent("pictures"), keyStore: key)
        documents = try DocumentBlobStore(directory: folder.appendingPathComponent("papers"), keyStore: key)
        let h = try SeattleTestMove(HouseholdStore())
        home = h
        let digest = DocumentBlobStore.sha256Hex(bytes)
        media = try Commands.addCapture(
            householdId: h.householdID, homeId: h.board.move.originHomeId,
            roomId: h.roomID, moveId: h.moveID, mediaType: .jpeg, widthPx: 3, heightPx: 3,
            byteCount: bytes.count, sha256: digest, takenAt: Date(), custodyPoint: .delivery,
            source: .camera, context: h.command())[0]
        paper = try DocumentCommands.recordDocumentReceived(
            householdId: h.householdID, moveId: h.moveID,
            sha256: digest, pageCount: 1, byteCount: bytes.count, channel: .fileImport,
            receivedAt: Date(), context: h.command())
        try h.store.appendLocalMedia(media)
        try h.store.appendLocalMedia(paper)
    }

    func clean() { try? FileManager.default.removeItem(at: root) }
    var territory: CustodyTrail {
        get throws { try home.store.custodyTrail(move: home.moveID, household: home.householdID) }
    }
    func put() throws {
        _ = try keys.keyCreatingIfNeeded(householdId: home.householdID)
        try pictures.encryptAndSave(plaintext: bytes, householdId: home.householdID, captureId: media.streamId)
        try documents.encryptAndSave(plaintext: bytes, householdId: home.householdID, documentId: paper.streamId)
    }
    func check(_ trail: CustodyTrail, progress: @Sendable (Int, Int) async -> Void = { _, _ in }) async throws
        -> CustodyFileReport
    {
        try await CustodyFileReport.check(
            trail, store: home.store, captures: pictures, documents: documents, progress: progress)
    }
}

@Suite struct CustodyFileTests {
    @Test func matchingMissingAndLockedAreIndependentOfTheRecordReference() async throws {
        let sample = try LocalCopy()
        defer { sample.clean() }
        let trail = try sample.territory
        #expect(trail.matching == 2 && trail.files.count == 2)
        #expect(trail.files.first?.digest == trail.files.last?.digest)
        let missing = try await sample.check(trail)
        #expect(missing.count(.missing) == 2)
        #expect(try sample.keys.loadKey(householdId: sample.home.householdID) == nil)
        try sample.put()
        let before = try sample.documents.loadCiphertext(documentId: sample.paper.streamId)
        let okay = try await sample.check(trail)
        #expect(okay.count(.matches) == 2)
        #expect(okay.applies(to: trail))
        for entry in trail.entries { #expect(okay.result(entry, in: trail) == .matches) }
        try sample.keys.delete(householdId: sample.home.householdID)
        let locked = try await sample.check(trail)
        #expect(locked.count(.locked) == 2)
        #expect(try sample.keys.loadKey(householdId: sample.home.householdID) == nil)
        #expect(try sample.documents.loadCiphertext(documentId: sample.paper.streamId) == before)
        #expect(try sample.territory == trail)
    }

    @Test func aDifferentUnchangedSizeCopyAndAnUnreadableFileRequireDifferentFollowUp() async throws {
        let sample = try LocalCopy()
        defer { sample.clean() }
        try sample.put()
        let trail = try sample.territory
        let other = Data(repeating: 23, count: sample.bytes.count)
        try sample.documents.encryptAndSave(
            plaintext: other, householdId: sample.home.householdID, documentId: sample.paper.streamId)
        let badDocument = try await sample.check(trail)
        #expect(badDocument.count(.different) == 1 && badDocument.count(.matches) == 1)
        let doc = try #require(trail.entries.first { $0.id == sample.paper.id })
        #expect(badDocument.result(doc, in: trail) == .different)
        // The same number of bytes is insufficient. Use opaque dummy bytes.
        let badFile = Data(repeating: 0, count: sample.bytes.count + BlobSizeLimit.gcmOverheadBytes)
        try sample.pictures.saveDownloadedCiphertext(badFile, captureId: sample.media.streamId)
        let unreadable = try await sample.check(trail)
        #expect(unreadable.count(.unreadable) == 1)
        #expect(unreadable.count(.different) == 1)
        #expect(try sample.pictures.loadCiphertext(captureId: sample.media.streamId) == badFile)
        let longer = Data(repeating: 4, count: 100_000)
        try sample.pictures.saveDownloadedCiphertext(longer, captureId: sample.media.streamId)
        let size = try await sample.check(trail)
        #expect(size.count(.different) == 2)
        #expect(try sample.pictures.loadCiphertext(captureId: sample.media.streamId) == longer)
        #expect(try sample.territory == trail)
    }

    @Test func checkAStackOfPaperworkWithMissingLocalCopies() async throws {
        let sample = try LocalCopy()
        defer { sample.clean() }
        try sample.put()
        let h = sample.home
        for i in 1...48 {
            let bytes = Data(repeating: UInt8(i), count: 4096)
            let receipt = try DocumentCommands.recordDocumentReceived(
                householdId: h.householdID, moveId: h.moveID, sha256: DocumentBlobStore.sha256Hex(bytes),
                pageCount: 1, byteCount: bytes.count, channel: .fileImport, receivedAt: Date(), context: h.command())
            try h.store.appendLocalMedia(receipt)
            if i.isMultiple(of: 3) { continue }
            try sample.documents.encryptAndSave(
                plaintext: bytes, householdId: h.householdID, documentId: receipt.streamId)
        }
        let trail = try sample.territory
        #expect(trail.matching == 50 && trail.files.count == 50)
        let result = try await sample.check(trail)
        #expect(result.count(.matches) == 34 && result.count(.missing) == 16)
        #expect(result.summary == "34 of 50 saved files match")
        #expect(try sample.territory == trail)
    }

    @Test func cancelAndReplacementCanNeverReturnThePreviousAllMatchResult() async throws {
        let sample = try LocalCopy()
        defer { sample.clean() }
        try sample.put()
        let trail = try sample.territory
        let task = Task {
            try await sample.check(trail) { _, _ in withUnsafeCurrentTask { $0?.cancel() } }
        }
        do {
            _ = try await task.value
            Issue.record("Cancelled check returned a report")
        } catch is CancellationError {}
        let report = try await sample.check(trail) { count, total in
            if count == total { try? sample.pictures.purgeLocalFile(captureId: sample.media.streamId) }
        }
        #expect(report.count(.changed) == 1)
        #expect(report.count(.matches) == 1)
    }

    @Test func deletingOneSourceMidCheckRetiresPendingAndPreviouslyDisplayedResults() async throws {
        let sample = try LocalCopy()
        defer { sample.clean() }
        try sample.put()
        let trail = try sample.territory
        let before = try await sample.check(trail)
        let h = sample.home
        let remove = try DocumentCommands.deleteDocument(
            householdId: h.householdID, documentId: sample.paper.streamId, context: h.command())
        do {
            _ = try await sample.check(trail) { n, _ in if n == 1 { try? h.store.append([remove]) } }
            Issue.record("Deleted evidence was retained")
        } catch MoveInputError.reference {}
        let now = try sample.territory
        #expect(!before.applies(to: now))
        #expect(before.result(trail.entries[0], in: now) == nil)
        #expect(now.files.count == 1 && now.files.first?.kind == .photo)
        #expect(try await sample.check(now).summary == "Saved file matches")
        #expect(now.reference != trail.reference)
        try h.store.append([sample.paper])
        #expect(try sample.territory == now)
        let deletes = try Commands.deleteCapture(
            householdId: h.householdID, captureId: sample.media.streamId, context: h.command())
        try h.store.append(deletes)
        try h.store.append([sample.media])
        #expect(try sample.territory.reference == nil)
        #expect(try sample.territory.entries.isEmpty)
        for event in try h.store.allEnvelopes(householdId: h.householdID) { #expect(event.custodyLink == nil) }
    }
}

@MainActor @Suite struct CustodySessionTests {
    @Test func clipboardAndResultsAreBoundToTheCurrentHouseholdAndFileSet() async throws {
        let sample = try LocalCopy()
        defer { sample.clean() }
        try sample.put()
        let h = sample.home
        let screen = CustodySession(move: h.moveID, household: h.householdID)
        let first = try sample.territory
        screen.receive(first)
        let reference = try #require(first.reference)
        screen.input = reference
        #expect(screen.comparison == .same)
        var copies = [String]()
        await screen.copyReference(in: h.store) { copies.append($0) }
        #expect(copies == [reference] && screen.copied)
        screen.startChecking()
        let old = try #require(screen.request)
        screen.stopChecking()
        await screen.check(old, store: h.store, captures: sample.pictures, documents: sample.documents)
        #expect(screen.report == nil)
        screen.startChecking()
        let key = try #require(screen.request)
        await screen.check(key, store: h.store, captures: sample.pictures, documents: sample.documents)
        #expect(screen.report?.count(.matches) == 2)
        screen.filter = .review
        #expect(screen.entries.isEmpty)
        screen.filter = .files
        #expect(screen.entries.count == 2)
        let pending = try h.store.pendingEnvelopes()
        try h.store.append(pending.map { $0.withRecordedAt(Date()) })
        screen.receive(try sample.territory)
        #expect(screen.report?.count(.matches) == 2)
        screen.filter = .pending
        #expect(screen.entries.isEmpty)
        try h.store.appendNative([h.board.record(.journal(.note, "Another check", capture: nil), context: h.command())])
        await screen.copyReference(in: h.store) { copies.append($0) }
        #expect(!screen.copied && copies == [reference])
        #expect(screen.report == nil && screen.comparison == .different)
        screen.receive(try sample.territory)
        #expect(screen.comparison == .different)
        #expect(screen.report == nil && screen.change != nil && screen.entries.count == 1)
        let other = CustodyScope(household: UUID(), move: h.moveID)
        screen.receive(try CustodyTrail([], in: other))
        #expect(screen.unavailable && screen.current == nil && screen.input.isEmpty)
        screen.close()
        #expect(!screen.unavailable && screen.filter == .all)
    }
}
