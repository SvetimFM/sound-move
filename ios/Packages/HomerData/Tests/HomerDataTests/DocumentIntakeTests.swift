import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// Exercise the writer that handles Files, the Home share inbox and scans.
/// All files are generated for this test in an isolated household.
@Suite struct DocumentIntakeTests {
    private typealias Input = DocumentIntake.Source
    private typealias Status = DocumentImportReceipt.Status
    private typealias Failure = DocumentImportIssue

    private struct Resident {
        let home: OfflineHouse
        let data: Data
        let url: URL
        let gate = DocumentProcessingGate()
        let access = DocumentImportAccess()

        var owner: UUID { home.owner }
        var move: UUID { home.move }
        var store: HouseholdStore { home.store }
        var files: DocumentBlobStore { home.files.documents }
        var inbox: URL { home.folder.appendingPathComponent("Inbox", isDirectory: true) }
        var entries: [SharedQueue.Entry] { SharedQueue.pending(in: inbox) }
        var target: SharedDestination { get throws { try SharedDestination(home.household.board) } }
        var digest: String { DocumentBlobStore.sha256Hex(data) }
        var identity: UUID {
            get throws {
                try DeterministicID.derive(
                    from: store.documentReceivedCommandId(
                        sha256: digest, householdId: owner, householdKey: home.key, moveID: move), index: 0)
            }
        }

        init() throws {
            home = try OfflineHouse()
            _ = try home.key
            data = TextPDFRenderer.render(
                title: "Fictional moving estimate",
                bodyText: "Company: Example Only\nTotal: $1,234.00\nPickup: April 24, 2027")
            url = try home.plain(data)
        }

        func share(_ inputs: [Data], message: Bool = false) throws {
            let batch = try SharePreparation(root: inbox, count: inputs.count + (message ? 1 : 0))
            for bytes in inputs { _ = try batch.add(file: home.plain(bytes), format: .pdf) }
            if message { _ = try batch.add(text: "Company: Only an example\nAdditional amount: $325\nZelle preferred") }
            try batch.publish()
        }

        func repeatShare() throws {
            let batch = try SharePreparation(root: inbox, count: 2)
            for _ in 0..<2 { _ = try batch.add(file: url, format: .pdf) }
            try batch.publish()
        }

        func importer(_ storage: HouseholdStorage? = nil) -> DocumentIntake {
            let session = storage ?? home.files
            return DocumentIntake(
                store: session.store, files: session.documents, keys: home.keys, gate: gate, access: access,
                deviceID: home.household.device, clock: home.household.clock)
        }

        func keep(_ source: DocumentIntake.Source, storage: HouseholdStorage? = nil) async throws
            -> DocumentImportReceipt
        {
            try await importer(storage).keep(source, householdID: owner, moveID: move)
        }

        func failure(_ expected: DocumentImportIssue, _ input: DocumentIntake.Source) async throws {
            let before = entries
            do {
                _ = try await keep(input)
                Issue.record("A rejected import returned a receipt.")
            } catch let issue as DocumentImportIssue {
                #expect(issue == expected)
                let copy = issue.errorDescription ?? ""
                #expect(!copy.isEmpty && !copy.contains(url.lastPathComponent) && !copy.contains(digest))
            }
            #expect(before == entries)
        }

        func newEvent(for id: UUID? = nil, count: Int? = nil) throws -> EventEnvelope {
            let cmd: UUID
            if let id {
                cmd = id
            } else {
                cmd = try store.documentReceivedCommandId(
                    sha256: digest, householdId: owner, householdKey: home.key, moveID: move)
            }
            return try DocumentCommands.recordDocumentReceived(
                householdId: owner, moveId: move, sha256: digest, pageCount: 1,
                byteCount: count ?? data.count, channel: .fileImport, receivedAt: Date(),
                context: .init(commandId: cmd, deviceId: home.household.device, hlcGenerator: home.household.clock))
        }

        func reserve() throws -> (DocumentImportAttempt, PreparedPDF) {
            let id = try identity
            guard
                case .ready(let ticket) = try store.reserveDocumentImport(
                    documentID: id, owner: owner, moveID: move, digest: digest, bytes: data.count)
            else { throw MoveInputError.reference }
            return try (
                ticket,
                PreparedPDF(
                    bytes: data, id: id, owner: owner, key: home.key, files: files, keys: home.keys, access: access)
            )
        }

        func reload() throws -> HouseholdStorage { try HouseholdStorage(root: home.folder, keyStore: home.keys) }

        func available(_ id: UUID, using storage: HouseholdStorage? = nil) throws {
            let folder = storage ?? home.files
            let current = try #require(try folder.store.document(id: id))
            #expect(current.moveId == move && current.householdId == owner && current.byteCount == data.count)
            #expect(current.sha256 == digest)
            let original = try folder.documents.verifiedDecryptedData(
                householdId: owner, documentId: id, expectedSHA256: current.sha256)
            #expect(original == data)
            let ciphertext = try Data(contentsOf: folder.documents.fileURL(documentId: id))
            #expect(ciphertext != data && !ciphertext.starts(with: Data("%PDF".utf8)))
        }

        func empty() throws {
            #expect(try store.documents(moveId: move).isEmpty)
            #expect(try store.pendingDocumentBlobUploads().isEmpty)
            #expect(try Data(contentsOf: url) == data)
        }
    }

    @Test func shareThenOpenFromDiskAndImportTheSamePDFTwice() async throws {
        let h = try Resident()
        defer { h.home.close() }
        try h.repeatShare()
        #expect(DocumentTextExtractor.previewIssue(h.data) == nil)
        let entries = h.entries
        try #require(entries.count == 2)
        let first = try await h.keep(.shared(entries[0].open(), h.target))
        let expected = try h.identity
        #expect(first.id == expected && first.status == .kept && !first.checkInbox)
        #expect(h.entries == [entries[1]])
        try h.available(first.id)
        let saved = try #require(try h.store.document(id: first.id))
        #expect(saved.channel == .shareSheet)
        #expect(try !h.store.allowsDocumentNetwork(householdID: h.owner, documentID: first.id))
        let count = try h.store.eventCount()
        let next = try h.reload()
        try h.available(first.id, using: next)
        let duplicate = try await h.keep(.shared(entries[1].open(), h.target), storage: next)
        #expect(duplicate.id == first.id && duplicate.status == .alreadyHere && !duplicate.checkInbox)
        let fromFiles = try await h.keep(.file(DocumentInbox.readSelection(h.url)), storage: next)
        #expect(fromFiles.status == .alreadyHere && fromFiles.id == first.id)
        #expect(try next.store.documents(moveId: h.move).count == 1)
        #expect(try next.store.pendingDocumentBlobUploads().count == 1)
        #expect(try next.store.eventCount() == count)
        #expect(h.entries.isEmpty)
        #expect(try Data(contentsOf: h.url) == h.data)
    }

    @Test func missingLocalCopyOfAnExistingRecordIsRestoredOnlyFromExactBytes() async throws {
        for uploaded in [false, true] {
            let h = try Resident()
            defer { h.home.close() }
            let event = try h.newEvent()
            let id = event.streamId
            if uploaded {
                try h.store.appendLocalMedia(event)
                try h.store.markDocumentBlobUploaded(documentId: id)
                try h.store.setDocumentNetwork(true, householdID: h.owner, documentID: id)
            } else {
                try h.store.append([event])
            }
            let settings = try h.store.onlineSettings()
            let paused = try h.store.setOnlinePaused(true, from: settings)
            let before = try h.store.eventCount()
            try h.share([h.data])
            let entry = try #require(h.entries.first)
            let copy = try entry.open()
            let receipt = try await h.keep(.shared(copy, h.target))
            #expect(receipt.status == .restored && !receipt.checkInbox && receipt.id == id)
            try h.available(id, using: h.reload())
            #expect(h.entries.isEmpty)
            #expect(try h.store.eventCount() == before)
            #expect(try h.store.pendingDocumentBlobUploads().isEmpty)
            #expect(try h.store.onlineSettings() == paused)
            #expect(try h.store.documentProcessingAttempts(documentId: id) == nil)
        }
    }

    @Test func missingKeyDifferentRecordedSizeAndCorruptLocalOriginalKeepTheCandidate() async throws {
        for variant in 0..<3 {
            let h = try Resident()
            defer { h.home.close() }
            let event = try h.newEvent(count: h.data.count + (variant == 1 ? 1 : 0))
            try h.store.append([event])
            let id = event.streamId
            let local = ProtectedBlob(url: h.files.fileURL(documentId: id))
            let held = Data("Preserved earlier copy".utf8)
            if variant == 0 { try h.home.keys.delete(householdId: h.owner) }
            if variant == 2 {
                try local.write(held)
                try held.write(to: local.saved[0])
            }
            try h.share([h.data])
            let entry = try #require(h.entries.first)
            let copy = try entry.open()
            try await h.failure(variant == 0 ? .key : .recovery, .shared(copy, h.target))
            if variant == 2 {
                #expect(try local.read() == held)
                #expect(try Data(contentsOf: local.saved[0]) == held)
            } else {
                #expect(local.position == .absent)
            }
            try copy.recheck()
            #expect(try h.store.documentProcessingAttempts(documentId: id) == nil)
            #expect(try h.store.pendingDocumentBlobUploads().isEmpty)
        }
    }

    @Test func sameNameDamagedCopyMessageAndWorkingCopyHaveIndependentOutcomes() async throws {
        let h = try Resident()
        defer { h.home.close() }
        let damaged = Data("%PDF-1.7\ndamaged practice file\n%%EOF\n".utf8)
        try h.share([damaged, damaged, h.data], message: true)
        let items = h.entries
        try #require(items.count == 4)
        let broken = try items[0].open()
        let duplicate = try items[1].open()
        try await h.failure(.read(.unreadable, held: true), .shared(broken, h.target))
        try await h.failure(.read(.unreadable, held: true), .shared(duplicate, h.target))
        let warning = try #require(try h.store.undeliverableImports(householdId: h.owner).first)
        #expect(!warning.card.canRetry && warning.moveId == h.move)
        #expect(try h.store.documentProcessingAttempts(documentId: warning.documentId)?.importAttempts == 1)
        try h.empty()
        let receipt = try await h.keep(.shared(items[2].open(), h.target))
        #expect(receipt.status == .kept)
        #expect(h.entries == [items[0], items[1], items[3]])
        try h.store.resolveImportWarning(warning, for: h.home.household.board.move, retry: false)
        #expect(h.entries == [items[0], items[1], items[3]])
        try duplicate.remove()
        #expect(h.entries == [items[0], items[3]])
        try broken.recheck()
        let message = try items[3].open()
        try await h.failure(.source, .shared(message, h.target))
        try h.available(receipt.id)
    }

    @Test func changingOrDiscardingAnEntryInvalidatesItsPreview() async throws {
        let h = try Resident()
        defer { h.home.close() }
        try h.repeatShare()
        let items = h.entries
        try #require(items.count == 2)
        let first = try items[0].open()
        let second = try items[1].open()
        try first.remove()
        try await h.failure(.source, .shared(first, h.target))
        let changed = TextPDFRenderer.render(title: "Updated total", bodyText: "An independently shared replacement")
        try changed.write(to: items[1].id, options: .atomic)
        try await h.failure(.source, .shared(second, h.target))
        #expect(try Data(contentsOf: items[1].id) == changed)
        try h.empty()
    }

    @Test func staleDestinationOverlappingReaderAndClosedReview() async throws {
        let h = try Resident()
        defer { h.home.close() }
        try h.share([h.data])
        let entry = try #require(h.entries.first)
        let copy = try entry.open()
        let target = try h.target
        let id = try h.identity
        try #require(h.gate.beginIfNotInFlight(id))
        try await h.failure(.busy, .shared(copy, target))
        h.gate.release(id)
        try h.home.household.act(.stage(.closed))
        try await h.failure(.changed, .shared(copy, target))
        try h.empty()
        #expect(try h.store.documentProcessingAttempts(documentId: id) == nil)
        let newTarget = try h.target
        #expect(newTarget.isClosed)
        let receipt = try await h.keep(.shared(copy, newTarget))
        #expect(receipt.status == .kept && h.entries.isEmpty)
    }

    @Test func switchedLookupOrCancelledReviewDoesNotCreateAnything() async throws {
        let h = try Resident()
        defer { h.home.close() }
        try h.share([h.data])
        let entry = try #require(h.entries.first)
        let preview = try entry.open()
        let input = try Input.shared(preview, h.target)
        let worker = h.importer()
        let owner = h.owner
        let move = h.move
        do {
            _ = try await worker.keep(input, householdID: UUID(), moveID: move)
            Issue.record("Another household used the preview.")
        } catch let failure as Failure { #expect(failure == .changed) }
        do {
            _ = try await worker.keep(input, householdID: owner, moveID: UUID())
            Issue.record("Another move used the preview.")
        } catch let failure as Failure { #expect(failure == .changed) }
        let waiting = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await worker.keep(input, householdID: owner, moveID: move)
        }
        do {
            _ = try await waiting.value
            Issue.record("Cancellation returned a receipt.")
        } catch is CancellationError {}
        h.access.invalidate()
        try await h.failure(.changed, input)
        try h.empty()
        try preview.recheck()
    }

    @Test func crashBeforeCommitCleansOnlyItsOwnEncryptedFileAfterRelaunch() throws {
        for phase in 0...3 {
            let h = try Resident()
            defer { h.home.close() }
            let id = try h.identity
            let (attempt, prepared) = try h.reserve()
            let unrelated = ProtectedBlob(url: h.files.fileURL(documentId: UUID()))
            let kept = Data("Another local file must survive".utf8)
            try unrelated.write(kept)
            try kept.write(to: prepared.local.saved[0])
            try h.store.reservePDFFile(prepared, attempt: attempt)
            if phase > 0 { try prepared.local.install(prepared.data, replacing: .absent) }
            if phase == 2 { try prepared.local.write(kept) }
            if phase == 3 { try h.store.append([h.newEvent()]) }
            try h.home.keys.delete(householdId: h.owner)
            for _ in 0...1 {
                let opened = try h.reload()
                #expect(try unrelated.read() == kept)
                #expect(try Data(contentsOf: prepared.local.saved[0]) == kept)
                switch phase {
                case 2: #expect(try prepared.local.read() == kept)
                case 3:
                    #expect(try prepared.local.read() == prepared.data)
                    #expect(try opened.store.document(id: id) != nil)
                default:
                    #expect(prepared.local.position == .absent)
                    #expect(try opened.store.document(id: id) == nil)
                }
                #expect(try opened.store.pendingDocumentBlobUploads().isEmpty)
            }
        }
    }

    @Test func keyReplacedAfterPreparationStopsTheWrite() throws {
        let h = try Resident()
        defer { h.home.close() }
        let (attempt, pending) = try h.reserve()
        let event = try h.newEvent()
        try h.home.keys.delete(householdId: h.owner)
        _ = try h.home.key
        #expect(throws: Failure.key) {
            try h.store.keepDocumentImport(attempt, event: event, related: [], destination: nil, pending: pending)
        }
        try h.empty()
        #expect(pending.local.position == .absent)
        try h.store.cancelDocumentImport(attempt)
        #expect(try h.store.documentProcessingAttempts(documentId: pending.id) == nil)
    }

    @Test func invalidatedSessionCannotPublishAfterPreparationAndHasNoUpload() throws {
        let h = try Resident()
        defer { h.home.close() }
        let (attempt, pending) = try h.reserve()
        let event = try h.newEvent()
        h.access.invalidate()
        #expect(throws: Failure.changed) {
            try h.store.keepDocumentImport(attempt, event: event, related: [], destination: nil, pending: pending)
        }
        try h.empty()
        #expect(pending.local.position == .absent)
    }

    @Test func unrecognizedFileAndItsPreservedCopySurviveBlockedImportAndRecovery() async throws {
        let h = try Resident()
        defer { h.home.close() }
        let id = try h.identity
        let local = try ProtectedBlob(url: h.files.fileURL(documentId: h.identity))
        let previous = Data("No permission to overwrite".utf8)
        try local.write(previous)
        try previous.write(to: local.saved[0])
        try h.share([h.data])
        let copy = try #require(h.entries.first).open()
        let input = try Input.shared(copy, h.target)
        let limit = DocumentProcessingPolicy.maxAttempts
        for index in 1...(limit + 1) {
            try await h.failure(.read(.other, held: index >= limit), input)
            #expect(try local.read() == previous)
            #expect(try Data(contentsOf: local.saved[0]) == previous)
            #expect(try h.store.documentProcessingAttempts(documentId: id)?.importAttempts == min(index, limit))
        }
        let warning = try #require(try h.store.undeliverableImports(householdId: h.owner).first)
        #expect(throws: MoveInputError.reference) {
            try h.store.beginProcessingAttempt(documentId: id, householdId: h.owner)
        }
        #expect(throws: MoveInputError.reference) {
            try h.store.recordProcessingFailure(documentId: id, error: "Test text")
        }
        #expect(throws: MoveInputError.reference) { try h.store.resetProcessingAttempts(documentId: id) }
        try h.store.resolveImportWarning(warning, for: h.home.household.board.move, retry: true)
        _ = try h.reload()
        try h.empty()
        try copy.recheck()
        try FileManager.default.removeItem(at: local.url)
        let result = try await h.keep(input)
        #expect(result.id == id && result.status == .kept && !result.checkInbox)
        #expect(try Data(contentsOf: local.saved[0]) == previous)
        try h.available(id)
    }

    @Test func everyDeliberateReimportHasItsOwnFiniteAttemptBudget() async throws {
        let h = try Resident()
        defer { h.home.close() }
        var deleted = Set<UUID>()
        for round in 0..<3 {
            let current = try h.identity
            #expect(!deleted.contains(current))
            if round > 0 {
                for _ in 1...DocumentProcessingPolicy.maxAttempts {
                    let (attempt, _) = try h.reserve()
                    #expect(attempt.id == current)
                }
                try await h.failure(.read(.other, held: true), .file(h.data))
                let warning = try #require(try h.store.undeliverableImports(householdId: h.owner).first)
                #expect(warning.documentId == current)
                try h.store.resolveImportWarning(warning, for: h.home.household.board.move, retry: true)
            }
            let receipt = try await h.keep(.file(h.data))
            #expect(receipt.status == .kept && receipt.id == current)
            try h.available(current)
            for old in deleted { #expect(try h.store.isDocumentTombstoned(documentId: old)) }
            let event = try DocumentCommands.deleteDocument(
                householdId: h.owner, documentId: current, context: h.home.household.command())
            try h.store.append([event])
            deleted.insert(current)
            #expect(try h.store.documents(moveId: h.move).isEmpty)
        }
    }

    /// Make a controlled change only after installation, while the
    /// writer uses its normal read-back path. No timers or mock success.
    private final class DuringReadBack: HouseholdKeyStoring, @unchecked Sendable {
        private let keys: InMemoryHouseholdKeyStore
        private let url: URL
        private let lock = NSLock()
        private var changed = false
        private let action: @Sendable () throws -> Void

        init(_ h: Resident, action: @escaping @Sendable () throws -> Void) throws {
            self.keys = h.home.keys
            self.url = try h.files.fileURL(documentId: h.identity)
            self.action = action
        }

        func loadKey(householdId: UUID) throws -> SymmetricKey? {
            let trigger = lock.withLock {
                guard !changed, FileManager.default.fileExists(atPath: url.path) else { return false }
                changed = true
                return true
            }
            if trigger { try action() }
            return try keys.loadKey(householdId: householdId)
        }

        func store(_ key: SymmetricKey, householdId: UUID) throws { try keys.store(key, householdId: householdId) }
        func delete(householdId: UUID) throws { try keys.delete(householdId: householdId) }
    }

    @Test func switchDuringReadBackRollsBackBothReceiptAndUpload() async throws {
        let h = try Resident()
        defer { h.home.close() }
        try h.share([h.data])
        let preview = try #require(h.entries.first).open()
        let access = h.access
        let keys = try DuringReadBack(h) { access.invalidate() }
        let writer = DocumentIntake(store: h.store, files: h.files, keys: keys, gate: h.gate, access: access,
            deviceID: h.home.household.device, clock: h.home.household.clock)
        let id = try h.identity
        do {
            _ = try await writer.keep(.shared(preview, h.target), householdID: h.owner, moveID: h.move)
            Issue.record("A switched household cannot receive a prepared PDF.")
        } catch let problem as DocumentImportIssue {
            #expect(problem == .changed)
        }
        try h.empty()
        try preview.recheck()
        #expect(!h.files.hasLocalFile(documentId: id))
        #expect(try h.store.documentProcessingAttempts(documentId: id) == nil)
        let reopened = try h.reload()
        #expect(try reopened.store.document(id: id) == nil)
        #expect(!reopened.documents.hasLocalFile(documentId: id))
    }

    @Test func replacementAfterInstallLeavesARealReceiptAndASeparateInboxProblem() async throws {
        let h = try Resident()
        defer { h.home.close() }
        try h.share([h.data])
        let preview = try #require(h.entries.first).open()
        let newCopy = TextPDFRenderer.render(title: "Replacement", bodyText: "A revised estimate to review")
        let keys = try DuringReadBack(h) { try newCopy.write(to: preview.entry.id, options: .atomic) }
        let writer = DocumentIntake(store: h.store, files: h.files, keys: keys, gate: h.gate, access: h.access,
            deviceID: h.home.household.device, clock: h.home.household.clock)
        let receipt = try await writer.keep(.shared(preview, h.target), householdID: h.owner, moveID: h.move)
        #expect(receipt.status == .kept && receipt.checkInbox)
        #expect(receipt.message.contains("PDF kept") && receipt.message.contains("Shared items"))
        try h.available(receipt.id, using: h.reload())
        #expect(try h.store.pendingDocumentBlobUploads().count == 1)
        #expect(h.entries.count == 1)
        #expect(try Data(contentsOf: preview.entry.id) == newCopy)
        #expect(throws: (any Error).self) { try preview.remove() }
        #expect(try h.store.undeliverableImports(householdId: h.owner).isEmpty)
    }

    @Test func paperKeepsItsOwnClassificationAndNoGatewayGrant() async throws {
        let h = try Resident()
        defer { h.home.close() }
        let destination = try PaperworkSession.Destination(h.home.household.board.move)
        let reviewed = PaperworkSession.Copy(ticket: UUID(), bytes: h.data, kind: .receipt, target: destination)
        let saved = try await h.keep(.paper(reviewed))
        try h.available(saved.id)
        let current = try #require(try h.store.document(id: saved.id))
        #expect(current.kind == .receipt && current.channel == .paperCopy)
        #expect(try !h.store.allowsDocumentNetwork(householdID: h.owner, documentID: saved.id))
        #expect(try h.store.pendingDocumentBlobUploads().count == 1)
    }
}
