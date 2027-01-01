import CryptoKit
import Foundation
import HomerContracts
import HomerDomain

/// One deliberately selected original. The share extension never gets
/// this writer. There is no gateway, inbox scan or automatic resumption.
public struct DocumentIntake: Sendable {
    public enum Source: Sendable {
        case file(Data)
        case paper(PaperworkSession.Copy)
        case shared(SharedQueue.Preview, SharedDestination)
    }
    private typealias Issue = DocumentImportIssue
    private typealias Receipt = DocumentImportReceipt

    private let store: HouseholdStore
    private let files: DocumentBlobStore
    private let keys: any HouseholdKeyStoring
    private let gate: DocumentProcessingGate
    private let access: DocumentImportAccess
    private let deviceID: UUID
    private let clock: HLCGenerator

    public init(
        store: HouseholdStore, files: DocumentBlobStore, keys: any HouseholdKeyStoring,
        gate: DocumentProcessingGate, access: DocumentImportAccess,
        deviceID: UUID, clock: HLCGenerator
    ) {
        self.store = store
        self.files = files
        self.keys = keys
        self.gate = gate
        self.access = access
        self.deviceID = deviceID
        self.clock = clock
    }

    private struct Selection {
        let owner: UUID
        let move: UUID
        let data: Data
        let channel: DocumentReceivedChannel
        let kind: DocumentKind?
        let copy: SharedQueue.Preview?
        let destination: SharedDestination?
        let paperTarget: PaperworkSession.Destination?
        let digest: String

        init(_ source: Source, householdID: UUID, moveID: UUID) throws {
            owner = householdID
            move = moveID
            switch source {
            case .file(let bytes):
                data = bytes
                channel = .fileImport
                kind = nil
                copy = nil
                destination = nil
                paperTarget = nil
            case .paper(let reviewed):
                guard reviewed.owner == householdID, reviewed.move == moveID else { throw Issue.changed }
                paperTarget = reviewed.target
                data = reviewed.bytes
                channel = .paperCopy
                kind = reviewed.kind
                copy = nil
                destination = nil
            case .shared(let preview, let target):
                guard case .pdf(let bytes) = preview.content, preview.entry.kind == .pdf else { throw Issue.source }
                guard target.move.id == moveID, target.move.householdId == householdID else { throw Issue.changed }
                data = bytes
                channel = .shareSheet
                kind = nil
                copy = preview
                destination = target
                paperTarget = nil
            }
            guard !DocumentInbox.exceedsMaxFileSize(byteCount: data.count) else {
                throw Issue.read(.tooLarge, held: false)
            }
            digest = DocumentBlobStore.sha256Hex(data)
            if let copy, copy.digest != digest { throw Issue.source }
        }

        func checkSource() throws {
            if let copy {
                do { try copy.recheck() } catch { throw Issue.source }
            }
        }

        func pageCount() async throws -> Int {
            // This app already produced the paper scan. Saving evidence
            // must not depend on a text layer or OCR.
            if channel == .paperCopy { return try PaperScan.pageCount(data) }
            return try await DocumentTextExtractor.extractDocumentText(fromPDFData: data).pageCount
        }
    }

    @concurrent public func keep(_ source: Source, householdID: UUID, moveID: UUID) async throws
        -> DocumentImportReceipt
    {
        do {
            try access.check()
            let input = try Selection(source, householdID: householdID, moveID: moveID)
            try input.checkSource()
            let move = try scope(input)
            let prior = try store.documents(moveId: moveID).first {
                $0.householdId == householdID && $0.sha256 == input.digest
            }
            // Fail closed when the local key is unavailable. Never allocate
            // a second, unkeyed identity while the key is still arriving.
            guard let key = try? keys.loadKey(householdId: householdID) else { throw Issue.key }
            let command = try store.documentReceivedCommandId(
                sha256: input.digest, householdId: householdID,
                householdKey: key, moveID: moveID)
            let id = prior?.id ?? DeterministicID.derive(from: command, index: 0)
            guard gate.beginIfNotInFlight(id) else { throw Issue.busy }
            defer { gate.release(id) }
            try access.check()
            let status: Receipt.Status
            if let prior {
                guard let file = OriginalFile(move: move, document: prior) else { throw Issue.changed }
                status = try existing(file, input: input, key: key)
            } else {
                try await create(input, id: id, command: command, key: key)
                status = .kept
            }
            return receipt(input, id: id, status: status)
        } catch let issue as Issue { throw issue } catch is CancellationError {
            throw CancellationError()
        } catch MoveInputError.reference { throw Issue.changed } catch { throw Issue.storage }
    }

    private func scope(_ input: Selection) throws -> MoveProjection {
        try access.check()
        guard try store.launchState().id == input.owner,
            let move = try store.move(id: input.move), move.householdId == input.owner
        else { throw Issue.changed }
        if let target = input.paperTarget, !target.matches(move) { throw Issue.changed }
        if let target = input.destination {
            let live = try store.helperBoard(id: input.move, household: input.owner)
            guard target.matches(live) else { throw Issue.changed }
        }
        return move
    }

    private func existing(_ file: OriginalFile, input: Selection, key: SymmetricKey) throws -> Receipt.Status {
        do {
            guard file.bytes == input.data.count, file.digest == input.digest else { throw Issue.recovery }
            let descriptor = BlobDescriptor(file)
            let url = files.fileURL(documentId: file.id.subject)
            let permission = try store.originalPermission(file)
            let status = descriptor.check(url: url, keys: keys)
            let pending: PreparedPDF?
            switch status {
            case .matches: pending = nil
            case .missing:
                pending = try PreparedPDF(
                    bytes: input.data, id: file.id.subject, owner: input.owner,
                    key: key, files: files, keys: keys, access: access)
            case .locked: throw Issue.key
            default: throw Issue.recovery
            }
            try input.checkSource()
            try access.check()
            // The existing subject owns this file. A restore creates no
            // event, upload row or permission, and never replaces bytes.
            try store.restoreOriginal(file, permission: permission, destination: input.destination) {
                try access.check()
                if let pending {
                    try pending.install(file: file)
                } else {
                    guard descriptor.check(url: url, keys: keys) == .matches else { throw Issue.recovery }
                }
                try access.check()
            }
            return pending == nil ? .alreadyHere : .restored
        } catch let issue as Issue { throw issue } catch is CancellationError { throw CancellationError() } catch {
            throw Issue.recovery
        }
    }

    private func create(_ input: Selection, id: UUID, command: UUID, key: SymmetricKey) async throws {
        let attempt: DocumentImportAttempt
        switch try store.reserveDocumentImport(
            documentID: id, owner: input.owner, moveID: input.move,
            digest: input.digest, bytes: input.data.count)
        {
        case .ready(let ticket): attempt = ticket
        case .blocked(let reason): throw Issue.read(reason, held: true)
        }

        do {
            try access.check()
            let pages = try await input.pageCount()
            try access.check()
            let pending = try PreparedPDF(
                bytes: input.data, id: id, owner: input.owner,
                key: key, files: files, keys: keys, access: access)
            try input.checkSource()
            _ = try scope(input)
            let context = CommandContext(commandId: command, deviceId: deviceID, hlcGenerator: clock)
            let event = try DocumentCommands.recordDocumentReceived(
                householdId: input.owner, moveId: input.move,
                sha256: input.digest, pageCount: pages, byteCount: input.data.count,
                channel: input.channel, receivedAt: Date(), context: context)
            let related = try input.kind.map { kind in
                try DocumentCommands.recordUserClassification(
                    householdId: input.owner, documentId: id, kind: kind,
                    context: CommandContext(deviceId: deviceID, hlcGenerator: clock))
            }
            try store.keepDocumentImport(
                attempt, event: event, related: related.map { [$0] } ?? [],
                destination: input.destination, pending: pending)
        } catch {
            if Task.isCancelled || error is CancellationError {
                try? store.cancelDocumentImport(attempt)
                throw CancellationError()
            }
            if let issue = error as? Issue, [.changed, .source, .key].contains(issue) {
                try? store.cancelDocumentImport(attempt)
                throw issue
            }
            if error is MoveInputError || (try? access.check()) == nil {
                try? store.cancelDocumentImport(attempt)
                throw Issue.changed
            }
            let reason = (error as? DocumentTextExtractor.ExtractionError)?.importReason ?? .other
            let held: Bool
            do { held = try store.failDocumentImport(attempt, reason: reason) } catch MoveInputError.reference {
                throw Issue.changed
            } catch { throw Issue.noRecord }
            throw Issue.read(reason, held: held)
        }
    }

    /// Only a successful, checked local save permits this one removal.
    /// If the entry changed after commit, a receipt still describes the
    /// save accurately. It asks for an inbox check instead of a new save.
    private func receipt(_ input: Selection, id: UUID, status: Receipt.Status) -> Receipt {
        var checkInbox = false
        if let copy = input.copy {
            do {
                let move = try scope(input)
                guard let value = try store.document(id: id),
                    let file = OriginalFile(move: move, document: value),
                    file.digest == input.digest, file.bytes == input.data.count,
                    BlobDescriptor(file).check(url: files.fileURL(documentId: id), keys: keys) == .matches
                else { throw Issue.recovery }
                _ = try store.originalPermission(file)
                try access.check()
                try copy.remove()
            } catch { checkInbox = true }
        }
        return Receipt(id: id, status: status, checkInbox: checkInbox)
    }
}
