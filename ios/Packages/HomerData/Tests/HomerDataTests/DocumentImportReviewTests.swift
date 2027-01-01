import CoreGraphics
import Foundation
import GRDB
import HomerContracts
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

@Suite struct DocumentImportReviewTests {
    typealias Attempt = DocumentImportAttempt
    typealias Reason = DocumentQuarantineCardBuilder.Reason
    private let digest = String(repeating: "a", count: 64)
    private func household() throws -> SeattleTestMove { try SeattleTestMove(HouseholdStore()) }
    private func reserve(_ h: SeattleTestMove, id: UUID = UUID(), for move: UUID? = nil) throws -> Attempt {
        guard
            case .ready(let attempt) = try h.store.reserveDocumentImport(
                documentID: id, owner: h.householdID, moveID: move ?? h.moveID, digest: digest, bytes: 517)
        else { throw MoveInputError.reference }
        return attempt
    }
    private func warnings(_ h: SeattleTestMove, for move: MoveProjection? = nil) throws -> [UndeliverableImport] {
        try h.store.undeliverableImports(householdId: h.householdID, move: move)
    }
    private func nextMove(_ h: SeattleTestMove) throws -> MoveProjection {
        let next = try MoveOpening(
            household: h.householdID, origin: MoveAddress.locality(city: "Seattle", state: "WA"),
            destination: MoveAddress.locality(city: "Bellevue", state: "WA"), date: nil,
            start: .extra(Money(amountCents: 1580, currency: "USD"), reason: "Practice"), context: h.command())
        try h.store.saveOpening(next)
        return try #require(try h.store.move(id: next.id))
    }
    private func receipt(
        _ h: SeattleTestMove, move: UUID? = nil, digest: String? = nil, bytes: Int = 517,
        channel: DocumentReceivedChannel = .shareSheet, context: CommandContext? = nil
    ) throws -> EventEnvelope {
        try DocumentCommands.recordDocumentReceived(
            householdId: h.householdID, moveId: move ?? h.moveID, sha256: digest ?? self.digest, pageCount: 1,
            byteCount: bytes, channel: channel, receivedAt: Date(), context: context ?? h.command())
    }

    @Test func knownFailuresAreImmediateAndNeverInviteAnIdenticalRetry() throws {
        let h = try household()
        let move = try h.board.move
        let cases: [(DocumentTextExtractor.ExtractionError, Reason)] = [
            (.unreadablePDF, .unreadable), (.emptyDocument, .emptyDocument), (.tooLong, .tooLarge),
            (.lockedPDF, .lockedPDF),
        ]
        for (failure, expected) in cases {
            let id = UUID()
            #expect(failure.isPermanent && failure.importReason == expected)
            let attempt = try reserve(h, id: id)
            #expect(try h.store.failDocumentImport(attempt, reason: failure.importReason))
            let record = try #require(try warnings(h, for: move).first)
            #expect(record.moveId == move.id && record.householdId == move.householdId)
            #expect(record.sha256 == digest && record.byteCount == 517)
            #expect(record.lastError == expected.rawValue)
            #expect(record.card.explanation == expected.explanation && !record.card.canRetry)
            guard
                case .blocked(let held) = try h.store.reserveDocumentImport(
                    documentID: id, owner: h.householdID, moveID: move.id, digest: digest, bytes: 517)
            else { throw MoveInputError.reference }
            #expect(held == expected)
            #expect(try h.store.documentProcessingAttempts(documentId: id)?.importAttempts == 1)
            #expect(throws: MoveInputError.reference) {
                try h.store.resolveImportWarning(record, for: move, retry: true)
            }
            #expect(throws: MoveInputError.reference) { try h.store.resetImportAttempts(documentId: id) }
            #expect(throws: MoveInputError.reference) { try h.store.removeUndeliverableImport(documentId: id) }
            try h.store.resolveImportWarning(record, for: move, retry: false)
            #expect(try h.store.documentProcessingAttempts(documentId: id) == nil)
            #expect(throws: MoveInputError.reference) { try h.store.failDocumentImport(attempt, reason: .other) }
        }
        #expect(try h.store.documents(moveId: move.id).isEmpty)
        #expect(try h.store.pendingDocumentBlobUploads().isEmpty)
    }

    @Test func busyDeviceAndInterruptedImportHaveOneFiniteRetryPath() throws {
        for crashed in [false, true] {
            let h = try household()
            let move = try h.board.move
            let id = UUID()
            let limit = DocumentProcessingPolicy.maxAttempts
            var requests: [Attempt] = []
            for index in 1...limit {
                let attempt = try reserve(h, id: id)
                requests.append(attempt)
                #expect(try h.store.documentProcessingAttempts(documentId: id)?.importAttempts == index)
                if !crashed {
                    let held = try h.store.failDocumentImport(attempt, reason: .other)
                    #expect(held == (index == limit))
                }
                if index < limit { #expect(try warnings(h).isEmpty) }
            }
            for _ in 0...2 {
                guard
                    case .blocked(.other) = try h.store.reserveDocumentImport(
                        documentID: id, owner: h.householdID, moveID: move.id, digest: digest, bytes: 517)
                else { throw MoveInputError.reference }
            }
            let old = try #require(try warnings(h, for: move).first)
            #expect(old.card.canRetry)
            #expect(try h.store.documentProcessingAttempts(documentId: id)?.importAttempts == limit)
            try h.store.resolveImportWarning(old, for: move, retry: true)
            #expect(try warnings(h).isEmpty)
            #expect(try h.store.documentProcessingAttempts(documentId: id)?.importAttempts == 0)
            let fresh = try reserve(h, id: id)
            for late in requests {
                #expect(throws: MoveInputError.reference) { try h.store.failDocumentImport(late, reason: .tooLarge) }
            }
            #expect(try h.store.failDocumentImport(fresh, reason: .lockedPDF))
            let warning = try #require(try warnings(h).first)
            #expect(warning != old && !warning.card.canRetry)
            #expect(throws: MoveInputError.reference) { try h.store.resolveImportWarning(old, for: move, retry: false) }
            #expect(try warnings(h) == [warning])
        }
    }

    @Test func sameBytesDifferentMovesAndLateActions() throws {
        let h = try household()
        let first = try h.board.move
        let second = try nextMove(h)
        let here = try reserve(h)
        let there = try reserve(h, for: second.id)
        #expect(throws: MoveInputError.reference) { try reserve(h, id: here.id, for: second.id) }
        #expect(throws: MoveInputError.reference) {
            try h.store.reserveDocumentImport(
                documentID: here.id, owner: UUID(), moveID: first.id, digest: digest, bytes: 517)
        }
        #expect(throws: MoveInputError.reference) {
            try h.store.reserveDocumentImport(
                documentID: here.id, owner: first.householdId, moveID: first.id,
                digest: String(repeating: "b", count: 64), bytes: 517)
        }
        #expect(throws: MoveInputError.reference) {
            try h.store.reserveDocumentImport(
                documentID: here.id, owner: first.householdId, moveID: first.id, digest: digest, bytes: 518)
        }
        #expect(throws: MoveInputError.reference) {
            try h.store.reserveDocumentImport(
                documentID: UUID(), owner: first.householdId, moveID: first.id, digest: "Private PDF.pdf", bytes: 517)
        }
        try h.store.failDocumentImport(here, reason: .emptyDocument)
        try h.store.failDocumentImport(there, reason: .emptyDocument)
        let a = try #require(try warnings(h, for: first).first)
        let b = try #require(try warnings(h, for: second).first)
        #expect(a.documentId == here.id && b.documentId == there.id && a.sha256 == b.sha256)
        #expect(try warnings(h, for: first) == [a])
        #expect(try warnings(h, for: second) == [b])
        #expect(try h.store.undeliverableImports(householdId: UUID(), move: first).isEmpty)
        #expect(throws: MoveInputError.reference) { try h.store.resolveImportWarning(a, for: second, retry: false) }
        #expect(throws: MoveInputError.reference) { try h.store.resolveImportWarning(b, for: first, retry: true) }
        #expect(try warnings(h).count == 2)
        #expect(a.label(index: 0, total: 2) != b.label(index: 1, total: 2))
        #expect(!a.label(index: 0, total: 2).contains(digest))
        try h.store.resolveImportWarning(a, for: first, retry: false)
        let newer = try reserve(h, id: here.id)
        try h.store.failDocumentImport(newer, reason: .emptyDocument)
        #expect(throws: MoveInputError.reference) { try h.store.resolveImportWarning(a, for: first, retry: false) }
        #expect(try warnings(h, for: second) == [b])
        #expect(try warnings(h).count == 2)
    }

    @Test func onlyTheExactReadCanCommitWithinTheCurrentDestination() throws {
        let h = try household()
        let original = try h.board
        let overview = SharedDestination(original)
        let second = try nextMove(h)
        let event = try receipt(h)
        let id = event.streamId
        let stale = try reserve(h, id: id)
        let fresh = try reserve(h, id: id)
        let other = try #require(try h.store.moveBoard(id: second.id))
        #expect(throws: MoveInputError.reference) {
            try h.store.completeDocumentImport(stale, event: event, destination: overview)
        }
        #expect(throws: MoveInputError.reference) { try h.store.completeDocumentImport(fresh, event: event) }
        #expect(throws: MoveInputError.reference) {
            try h.store.completeDocumentImport(fresh, event: event, destination: SharedDestination(other))
        }
        #expect(try h.store.documents(moveId: h.moveID).isEmpty)
        #expect(try h.store.pendingDocumentBlobUploads().isEmpty)
        try h.act(.stage(.closed))
        #expect(throws: MoveInputError.reference) {
            try h.store.completeDocumentImport(fresh, event: event, destination: overview)
        }
        #expect(try h.store.document(id: id) == nil)
        let current = try SharedDestination(h.board)
        #expect(current.isClosed)
        try h.store.completeDocumentImport(fresh, event: event, destination: current)
        #expect(try h.store.documents(moveId: h.moveID).map(\.id) == [id])
        #expect(try h.store.documents(moveId: second.id).isEmpty)
        #expect(try h.store.pendingDocumentBlobUploads().count == 1)
        #expect(throws: MoveInputError.reference) { try h.store.failDocumentImport(fresh, reason: .emptyDocument) }
        #expect(throws: MoveInputError.reference) {
            try h.store.completeDocumentImport(fresh, event: event, destination: current)
        }
        #expect(throws: MoveInputError.reference) { try reserve(h, id: id) }
        #expect(throws: (any Error).self) {
            try h.store.authorizeOnline(.quote(document: id), householdID: h.householdID, moveID: h.moveID)
        }
        #expect(try warnings(h).isEmpty)
    }

    @Test func aConcurrentSavedDocumentWinsAgainstAReaderAndItsFailure() throws {
        let h = try household()
        let event = try receipt(h, channel: .fileImport)
        let attempt = try reserve(h, id: event.streamId)
        try h.store.append([event])
        #expect(throws: MoveInputError.reference) { try h.store.failDocumentImport(attempt, reason: .tooLarge) }
        #expect(throws: MoveInputError.reference) { try h.store.completeDocumentImport(attempt, event: event) }
        #expect(try warnings(h).isEmpty)
        #expect(try h.store.document(id: event.streamId) != nil)
        try h.store.beginProcessingAttempt(documentId: event.streamId, householdId: h.householdID)
        #expect(try h.store.documentProcessingAttempts(documentId: event.streamId)?.processingAttempts == 1)
        #expect(try warnings(h).isEmpty)
    }

    @Test func moveErasureDropsUnfinishedAndFailedRowsOnBothDevices() throws {
        let h = try household()
        let first = try h.board.move
        let next = try nextMove(h)
        let second = try HouseholdStore()
        try second.append(h.store.allEnvelopes(householdId: h.householdID))
        let event = try receipt(h, channel: .fileImport)
        let local = try reserve(h)
        let reading = try reserve(h, id: event.streamId)
        let keep = try reserve(h, for: next.id)
        try h.store.failDocumentImport(local, reason: .unreadable)
        try h.store.failDocumentImport(keep, reason: .lockedPDF)
        guard
            case .ready(let received) = try second.reserveDocumentImport(
                documentID: local.id, owner: h.householdID, moveID: h.moveID, digest: digest, bytes: 517)
        else { throw MoveInputError.reference }
        try second.failDocumentImport(received, reason: .unreadable)
        let review = try h.store.reviewMoveRemoval(h.moveID, in: h.householdID)
        try h.store.removeMove(review, context: h.command())
        try second.append([Commands.eraseMove(first, context: h.command())])
        #expect(try second.documentProcessingAttempts(documentId: local.id) == nil)
        #expect(try second.undeliverableImports(householdId: h.householdID).isEmpty)
        #expect(try h.store.documentProcessingAttempts(documentId: local.id) == nil)
        #expect(try h.store.documentProcessingAttempts(documentId: reading.id) == nil)
        #expect(try warnings(h).map(\.documentId) == [keep.id])
        #expect(throws: MoveInputError.reference) { try h.store.failDocumentImport(reading, reason: .tooLarge) }
        #expect(throws: MoveInputError.reference) { try h.store.completeDocumentImport(reading, event: event) }
        #expect(throws: MoveInputError.reference) { try reserve(h) }
    }

    @Test func openingALegacyStorePreservesKnownReasonsAndDropsUntrustedText() throws {
        let database = try DatabaseQueue()
        let migrator = Migrations.migrator()
        try migrator.migrate(database, upTo: "v31_guidedFiles")
        let owner = UUID().uuidString
        let details = [
            "Provider /private/tmp/person/Cedar Lane", "tooLong", "unreadablePDF", "emptyDocument", "x emptyDocument",
        ]
        try database.write { db in
            for detail in details {
                try db.execute(
                    sql:
                        "INSERT INTO document_processing_attempts (documentId,householdId,importAttempts,quarantined,lastError,updatedAt) VALUES(?,?,1,1,?,?)",
                    arguments: [UUID().uuidString, owner, detail, Date()])
            }
        }
        try migrator.migrate(database)
        try migrator.migrate(database)
        let rows = try database.read { db in try DocumentProcessingAttemptRow.fetchAll(db) }
        #expect(rows.count == details.count)
        #expect(rows.allSatisfy { $0.importMoveId == nil && $0.importRevision == nil && $0.importByteCount == nil })
        #expect(
            rows.compactMap(\.lastError).sorted()
                == [Reason.other.rawValue, Reason.other.rawValue, "tooLong", "unreadablePDF", "emptyDocument"].sorted())
        let flagged = rows.compactMap(UndeliverableImport.init)
        #expect(flagged.count == details.count && flagged.filter(\.card.canRetry).count == 2)
    }

    @Test func legacyWarningDoesNotInventADestinationOrDiscloseAProviderName() throws {
        let h = try household()
        let move = try h.board.move
        let id = UUID()
        try h.store.beginImportAttempt(documentId: id, householdId: h.householdID)
        try h.store.recordImportFailure(documentId: id, error: "Private name and path", quarantine: true)
        #expect(try warnings(h, for: move).first?.lastError == Reason.other.rawValue)
        let warning = try #require(try warnings(h, for: move).first)
        #expect(warning.moveId == nil && warning.label(index: 0, total: 1).contains("Move unknown"))
        #expect(warning.card.canRetry)
        try h.store.resolveImportWarning(warning, for: move, retry: true)
        #expect(try warnings(h).isEmpty)
        #expect(try h.store.documents(moveId: h.moveID).isEmpty)
        #expect(try h.store.pendingDocumentBlobUploads().isEmpty)
        #expect(throws: MoveInputError.reference) { try h.store.resolveImportWarning(warning, for: move, retry: true) }
    }

    @Test func erasingAHouseholdInvalidatesWarningsAndEveryOpenReader() throws {
        let h = try household()
        let move = try h.board.move
        let a = try reserve(h)
        let b = try reserve(h)
        try h.store.failDocumentImport(a, reason: .emptyDocument)
        let warning = try #require(try warnings(h).first)
        let keys = InMemoryHouseholdKeyStore()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let captures = try CaptureBlobStore(directory: root.appendingPathComponent("Photos"), keyStore: keys)
        let documents = try DocumentBlobStore(directory: root.appendingPathComponent("Files"), keyStore: keys)
        try h.store.wipeLocalHouseholdCompletely(
            householdId: h.householdID, captureBlobStore: captures, documentBlobStore: documents, keyStore: keys)
        #expect(try warnings(h).isEmpty)
        #expect(try h.store.documentProcessingAttempts(documentId: b.id) == nil)
        #expect(throws: MoveInputError.reference) { try h.store.failDocumentImport(b, reason: .other) }
        #expect(throws: MoveInputError.reference) { try h.store.resolveImportWarning(warning, for: move, retry: false) }
        #expect(throws: MoveInputError.reference) { try reserve(h) }
    }

    @Test func oldAndNewActionsRemainSeparateForIdenticalPendingCopies() throws {
        let h = try household()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let source = root.appendingPathComponent("Same name.pdf")
        let original = Data("%PDF-1.7\nsynthetic queue fixture\n%%EOF\n".utf8)
        try original.write(to: source)
        let inbox = root.appendingPathComponent("Inbox", isDirectory: true)
        let batch = try SharePreparation(root: inbox, count: 2)
        for _ in 0..<2 { _ = try batch.add(file: source, format: .pdf) }
        try batch.publish()
        let entries = SharedQueue.pending(in: inbox)
        try #require(entries.count == 2)
        let a = try entries[0].open()
        let b = try entries[1].open()
        #expect(a.digest == b.digest)
        guard
            case .ready(let attempt) = try h.store.reserveDocumentImport(
                documentID: UUID(), owner: h.householdID, moveID: h.moveID, digest: a.digest, bytes: original.count)
        else { throw MoveInputError.reference }
        try h.store.failDocumentImport(attempt, reason: .unreadable)
        let warning = try #require(try warnings(h).first)
        try h.store.resolveImportWarning(warning, for: h.board.move, retry: false)
        #expect(SharedQueue.pending(in: inbox) == entries)
        try b.remove()
        #expect(SharedQueue.pending(in: inbox) == [entries[0]])
        #expect(throws: (any Error).self) { try b.remove() }
        try a.recheck()
        try a.remove()
        #expect(SharedQueue.pending(in: inbox).isEmpty)
        #expect(try Data(contentsOf: source) == original)
    }

    @Test func aLockedPDFDoesNotBecomeAnEmptyOrDamagedFile() async throws {
        let data = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        var box = CGRect(x: 0, y: 0, width: 175, height: 175)
        let options =
            [
                kCGPDFContextUserPassword as String: "fictional unlock",
                kCGPDFContextOwnerPassword as String: "test owner",
            ] as CFDictionary
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, options))
        context.beginPDFPage(nil)
        context.fill(box)
        context.endPDFPage()
        context.closePDF()
        let fixture = data as Data
        #expect(DocumentTextExtractor.previewIssue(fixture) == .lockedPDF)
        #expect(DocumentTextExtractor.previewIssue(Data()) == .unreadablePDF)
        #expect(try #require(PDFDocument(data: fixture)).isLocked)
        await #expect(throws: DocumentTextExtractor.ExtractionError.lockedPDF) {
            try await DocumentTextExtractor.extractDocumentText(fromPDFData: fixture)
        }
    }
}
