import Foundation
import GRDB
import HomerDomain

/// A reservation for one local file read. Only the store can issue it.
/// No original data, path, security bookmark or message is persisted here.
public struct DocumentImportAttempt: Sendable {
    let id: UUID
    let owner: UUID
    let move: UUID
    let revision: UUID
    let digest: String
    let bytes: Int

    public enum Start: Sendable {
        case ready(DocumentImportAttempt)
        case blocked(DocumentQuarantineCardBuilder.Reason)
    }

    static func start(
        _ id: UUID, owner: UUID, move: UUID, digest: String, bytes: Int, db: Database
    ) throws -> Start {
        let key = id.uuidString
        guard digest.utf8.count == 64,
            digest.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
            bytes >= 0, try HouseholdStore.launchState(db).id == owner,
            try MoveRow.fetchOne(db, key: move.uuidString)?.householdId == owner.uuidString,
            try WipedHouseholdRow.fetchOne(db, key: owner.uuidString) == nil,
            try !HouseholdStore.streamHasTombstone(streamId: id, db: db),
            try DocumentRow.fetchOne(db, key: key) == nil
        else { throw MoveInputError.reference }
        let revision = UUID()
        var row =
            try DocumentProcessingAttemptRow.fetchOne(db, key: key)
            ?? DocumentProcessingAttemptRow(
                documentId: key, householdId: owner.uuidString, importAttempts: 0, processingAttempts: 0,
                quarantined: false, lastError: nil, updatedAt: Date(), sha256: digest)
        guard row.householdId == owner.uuidString,
            row.importMoveId == nil || row.importMoveId == move.uuidString,
            row.sha256 == nil || row.sha256 == digest,
            row.importByteCount == nil || row.importByteCount == bytes
        else { throw MoveInputError.reference }

        if row.quarantined {
            return .blocked(DocumentQuarantineCardBuilder.reason(lastError: row.lastError))
        }
        row.importMoveId = move.uuidString
        row.importRevision = revision.uuidString
        row.importByteCount = bytes
        row.sha256 = digest
        row.updatedAt = Date()
        // A crash can use the last attempt before the error handler runs.
        // Publish a warning here instead of incrementing a fourth time.
        if !DocumentProcessingPolicy.shouldAttemptImport(attemptsSoFar: row.importAttempts, quarantined: false) {
            row.quarantined = true
            row.lastError = DocumentQuarantineCardBuilder.Reason.other.rawValue
            try row.save(db)
            return .blocked(.other)
        }
        row.importAttempts += 1
        row.lastError = nil
        try row.save(db)
        return .ready(.init(id: id, owner: owner, move: move, revision: revision, digest: digest, bytes: bytes))
    }

    private func current(_ db: Database) throws -> DocumentProcessingAttemptRow {
        guard var row = try DocumentProcessingAttemptRow.fetchOne(db, key: id.uuidString),
            row.householdId == owner.uuidString, row.importMoveId == move.uuidString,
            row.sha256 == digest, row.importRevision == revision.uuidString, row.importByteCount == bytes,
            !row.quarantined, row.importAttempts > 0, row.lastError == nil,
            try HouseholdStore.launchState(db).id == owner,
            try MoveRow.fetchOne(db, key: move.uuidString)?.householdId == owner.uuidString,
            try WipedHouseholdRow.fetchOne(db, key: owner.uuidString) == nil,
            try !HouseholdStore.streamHasTombstone(streamId: id, db: db),
            try DocumentRow.fetchOne(db, key: id.uuidString) == nil
        else { throw MoveInputError.reference }
        // Invalidate the reader on either outcome. A warning will have its
        // own identity, including after resetting and retrying the same bytes.
        row.importRevision = UUID().uuidString
        row.updatedAt = Date()
        return row
    }

    func validate(_ db: Database) throws { _ = try current(db) }

    /// A changed selection, a deliberate cancellation or a switch is
    /// separate from an interrupted process and from a failed file read.
    func cancel(_ db: Database) throws {
        var row = try current(db)
        row.importAttempts -= 1
        row.importRevision = nil
        if row.importAttempts == 0 && row.processingAttempts == 0 {
            try row.delete(db)
        } else {
            try row.update(db)
        }
    }

    @discardableResult
    func fail(_ reason: DocumentQuarantineCardBuilder.Reason, db: Database) throws -> Bool {
        var row = try current(db)
        row.lastError = reason.rawValue
        row.quarantined = DocumentProcessingPolicy.shouldQuarantineImportFailure(
            isPermanentFailure: !reason.canRetry, attemptsAfterThisOne: row.importAttempts)
        try row.update(db)
        return row.quarantined
    }

    /// Inside the same transaction as document.received. A rejection of
    /// the event also rolls back consumption of the reservation.
    func finish(_ db: Database) throws {
        var row = try current(db)
        row.importRevision = nil
        row.importByteCount = nil
        try row.update(db)
    }
}

/// An import that never reached document.received. Neither a digest nor
/// an error authorizes access to a pending copy.
public struct UndeliverableImport: Hashable, Sendable {
    public let documentId: UUID
    public let householdId: UUID
    public let moveId: UUID?
    public let sha256: String?
    public let lastError: String?
    public let date: Date
    public let byteCount: Int?
    let revision: String?

    init?(_ row: DocumentProcessingAttemptRow) {
        guard row.quarantined, let id = UUID(uuidString: row.documentId),
            let owner = UUID(uuidString: row.householdId)
        else { return nil }
        if let key = row.importMoveId {
            guard let move = UUID(uuidString: key) else { return nil }
            moveId = move
        } else {
            moveId = nil
        }
        documentId = id
        householdId = owner
        sha256 = row.sha256
        lastError = row.lastError.map { DocumentQuarantineCardBuilder.reason(lastError: $0).rawValue }
        date = row.updatedAt
        byteCount = row.importByteCount
        revision = row.importRevision
    }

    public var card: DocumentQuarantineCard {
        DocumentQuarantineCardBuilder.card(documentId: documentId, lastError: lastError)
    }

    public func applies(to move: MoveProjection) -> Bool {
        move.householdId == householdId && (moveId == nil || move.id == moveId)
    }

    public func label(index: Int, total: Int) -> String {
        let name = moveId == nil ? "Earlier import · Move unknown" : "PDF import"
        guard total > 1, index >= 0, index < total else { return name }
        return "\(name) · \(index + 1) of \(total)"
    }

    func resolve(for move: MoveProjection, retry: Bool, db: Database) throws {
        guard applies(to: move), !retry || card.canRetry,
            try HouseholdStore.launchState(db).id == householdId,
            try MoveRow.fetchOne(db, key: move.id.uuidString)?.householdId == householdId.uuidString,
            try WipedHouseholdRow.fetchOne(db, key: householdId.uuidString) == nil,
            try DocumentRow.fetchOne(db, key: documentId.uuidString) == nil,
            var row = try DocumentProcessingAttemptRow.fetchOne(db, key: documentId.uuidString),
            Self(row) == self
        else { throw MoveInputError.reference }
        if retry {
            row.importAttempts = 0
            row.importRevision = UUID().uuidString
            row.lastError = nil
            row.quarantined = false
            row.updatedAt = Date()
            try row.update(db)
        } else {
            try row.delete(db)
        }
    }
}
