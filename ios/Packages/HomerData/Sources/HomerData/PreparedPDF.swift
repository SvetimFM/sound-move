import CryptoKit
import Foundation
import GRDB
import HomerDomain

/// A lookup or change of household retires the current token. A later
/// successful lookup, even for the same account, cannot reopen it.
public final class DocumentImportAccess: @unchecked Sendable {
    private let lock = NSLock()
    private var live = true

    public init() {}
    public func invalidate() { lock.withLock { live = false } }
    func check() throws {
        try Task.checkCancellation()
        guard lock.withLock({ live }) else { throw DocumentImportIssue.changed }
    }
}

/// The app owns the initial choice of accounts. Only the data layer can
/// produce and publish these encrypted bytes. Never swap out a file left
/// here by a download, another writer or an older version of Homer.
struct PreparedPDF: Sendable {
    let id: UUID
    let owner: UUID
    let data: Data
    let digest: Data
    let files: DocumentBlobStore
    let keys: any HouseholdKeyStoring
    let access: DocumentImportAccess
    var local: ProtectedBlob { ProtectedBlob(url: files.fileURL(documentId: id)) }

    init(
        bytes: Data, id: UUID, owner: UUID, key: SymmetricKey, files: DocumentBlobStore, keys: any HouseholdKeyStoring,
        access: DocumentImportAccess
    ) throws {
        try access.check()
        self.id = id
        self.owner = owner
        self.files = files
        self.keys = keys
        self.access = access
        guard let current = try? keys.loadKey(householdId: owner), current == key else { throw DocumentImportIssue.key }
        data = try BlobCipher.seal(plaintext: bytes, key: key, kind: .document, householdId: owner, recordId: id)
        digest = Data(SHA256.hash(data: data))
    }

    func install(file: OriginalFile) throws {
        try access.check()
        guard file.id.document, file.id.subject == id, file.id.household == owner else {
            throw DocumentImportIssue.changed
        }
        guard let key = try? keys.loadKey(householdId: owner) else { throw DocumentImportIssue.key }
        let descriptor = BlobDescriptor(file)
        guard (try? descriptor.verify(data, key: key)) == true else { throw DocumentImportIssue.key }
        try access.check()
        try local.install(data, replacing: .absent)
        try access.check()
        guard descriptor.check(url: local.url, keys: keys) == .matches else { throw DocumentImportIssue.storage }
        try access.check()
    }
}

/// The journal stores an encrypted-file fingerprint, never the PDF or
/// the digest of the original. A completed document and all recovery
/// copies take precedence over a row left by a stopped writer.
struct PreparedPDFRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "preparedPDFs"
    let id: String
    let digest: Data

    init(_ pending: PreparedPDF) {
        id = pending.id.uuidString
        digest = pending.digest
    }

    func reserve(_ pending: PreparedPDF, attempt: DocumentImportAttempt, db: Database) throws {
        try pending.access.check()
        try attempt.validate(db)
        guard attempt.id == pending.id, attempt.owner == pending.owner, id == pending.id.uuidString,
            pending.digest == digest, pending.local.position == .absent,
            try DocumentBlobRow.fetchOne(db, key: id) == nil
        else { throw DocumentImportIssue.storage }
        try insert(db)
    }

    func publish(_ pending: PreparedPDF, db: Database) throws {
        try pending.access.check()
        guard id == pending.id.uuidString, digest == pending.digest,
            try Self.fetchOne(db, key: id)?.digest == digest,
            let value = try DocumentRow.fetchOne(db, key: id)?.toProjection(),
            let move = try MoveRow.fetchOne(db, key: value.moveId.uuidString)?.toProjection(),
            let file = OriginalFile(move: move, document: value)
        else { throw DocumentImportIssue.changed }
        try pending.install(file: file)
        guard try Self.deleteOne(db, key: id) else { throw DocumentImportIssue.storage }
        try pending.access.check()
    }

    static func recover(only pending: PreparedPDF? = nil, files: DocumentBlobStore, db: Database) throws {
        for mark in try fetchAll(db) {
            if let pending, mark.id != pending.id.uuidString || mark.digest != pending.digest { continue }
            guard let id = UUID(uuidString: mark.id), id.uuidString == mark.id, mark.digest.count == 32 else {
                continue
            }
            if try DocumentRow.fetchOne(db, key: mark.id) == nil, try DocumentBlobRow.fetchOne(db, key: mark.id) == nil
            {
                try ProtectedBlob(url: files.fileURL(documentId: id)).removePreparation(digest: mark.digest)
            }
            try deleteOne(db, key: mark.id)
        }
    }
}
