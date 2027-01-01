import CryptoKit
import Foundation
import HomerDomain

/// Local, on-disk storage for documents' encrypted blobs - a PDF's plaintext bytes, never its
/// extracted text (`DocumentTextExtractor` works on a decrypted copy in memory only). Mirrors
/// `CaptureBlobStore` closely (same directory-per-kind layout, same key handling, same
/// `BlobCipher`, now generalized to `kind: .document` with its own AAD domain -
/// docs/briefs/phase-1b-ios-quote-flow.md), but has no image pipeline to run first: a document's
/// bytes are stored exactly as ingested; the only "processing" is hashing and encrypting them.
public final class DocumentBlobStore: Sendable {
    private let directory: URL
    private let keyStore: any HouseholdKeyStoring

    public enum Error: Swift.Error, Equatable, Sendable {
        /// Same meaning as `CaptureBlobStore.Error.householdKeyUnavailable`: this device hasn't
        /// received the household's key yet. Never generate a new one to work around it.
        case householdKeyUnavailable
        /// Fix round 1 item M1 (security review): the decrypted plaintext's own SHA-256 doesn't
        /// match the hash `document.received` committed. `BlobCipher`'s AES-GCM AAD already stops
        /// a ciphertext from being moved onto another document, household or kind - it does not
        /// stop a *correctly* sealed but *different* plaintext under this exact document's own
        /// key, AAD and id (a bug, a re-import mismatch, or another key holder). Thrown by
        /// `verifiedDecryptedData`, never by plain `decryptedData`.
        case hashMismatch
    }

    public init(directory: URL, keyStore: any HouseholdKeyStoring) throws {
        self.directory = directory
        self.keyStore = keyStore
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Application Support/DocumentBlobs - the default location for a real app (tests pass an
    /// isolated temporary directory instead), alongside CaptureBlobStore's own CaptureBlobs.
    public static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("DocumentBlobs", isDirectory: true)
    }

    public func fileURL(documentId: UUID) -> URL {
        directory.appendingPathComponent(documentId.uuidString).appendingPathExtension("blob")
    }

    public func hasLocalFile(documentId: UUID) -> Bool {
        FileManager.default.fileExists(atPath: fileURL(documentId: documentId).path)
    }

    /// What `DocumentCommands.recordDocumentReceived` needs that isn't already known to the
    /// caller: the stored plaintext's size and hash.
    public struct ProcessedDocument: Sendable {
        public let byteCount: Int
        /// 64 lowercase hex characters: SHA-256 of the stored plaintext bytes, before encryption
        /// - verifies what the document actually contains regardless of which device holds the
        /// key, the same guarantee `CaptureBlobStore.ProcessedCapture.sha256` gives a photo.
        public let sha256: String
    }

    /// Hashes and encrypts `rawData` (a document's plaintext bytes, exactly as ingested - no
    /// downsampling or re-encoding, unlike a capture's image) and saves it locally.
    public func processAndSave(rawData: Data, householdId: UUID, documentId: UUID) throws -> ProcessedDocument {
        let sha256 = Self.sha256Hex(rawData)
        try encryptAndSave(plaintext: rawData, householdId: householdId, documentId: documentId)
        return ProcessedDocument(byteCount: rawData.count, sha256: sha256)
    }

    /// 64 lowercase hex characters: SHA-256 of `data`. Exposed so a caller (`AppEnvironment`,
    /// fix round 1 item 5 - "documentId... deterministic from the plaintext SHA-256") can derive
    /// a document's id from exactly the same hash this type stores alongside it, computed once -
    /// not a second, possibly-inconsistent hashing of the same bytes.
    public static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Encrypts `plaintext` with the household's key (AES-GCM, `BlobCipher`, `kind: .document`)
    /// and writes the ciphertext locally. The AAD binds the ciphertext to exactly this household
    /// and document, under the document AAD domain - never the capture one, even if a document
    /// and a capture ever shared an id.
    public func encryptAndSave(plaintext: Data, householdId: UUID, documentId: UUID) throws {
        guard let key = try keyStore.loadKey(householdId: householdId) else {
            throw Error.householdKeyUnavailable
        }
        let ciphertext = try BlobCipher.seal(plaintext: plaintext, key: key, kind: .document, householdId: householdId, recordId: documentId)
        try write(ciphertext, documentId: documentId)
    }

    /// Writes ciphertext fetched from the cloud. No decryption is attempted here, mirroring
    /// `CaptureBlobStore.saveDownloadedCiphertext` - a device can receive a document's blob
    /// before it has the household's key.
    public func saveDownloadedCiphertext(_ data: Data, documentId: UUID) throws {
        try write(data, documentId: documentId)
    }

    // Only the first arrival can fill an empty slot, even if a second
    // download and a verified repair were concurrently in flight.
    func acceptDownload(_ data: Data, documentId: UUID) throws {
        try ProtectedBlob(url: fileURL(documentId: documentId)).write(data, ifAbsent: true)
    }

    public func loadCiphertext(documentId: UUID) throws -> Data? {
        try ProtectedBlob(url: fileURL(documentId: documentId)).read()
    }

    /// Decrypts the locally-stored blob - for on-device text extraction or for showing the
    /// user's own PDFView, never sent anywhere as ciphertext's inverse. `nil` when there is no
    /// local file yet; throws `.householdKeyUnavailable` when the file is present but the key
    /// has not arrived, and `BlobCipher.Error.decryptionFailed` for a wrong key, a wrong/tampered
    /// AAD, or corrupt ciphertext.
    public func decryptedData(householdId: UUID, documentId: UUID) throws -> Data? {
        guard let ciphertext = try loadCiphertext(documentId: documentId) else { return nil }
        guard let key = try keyStore.loadKey(householdId: householdId) else {
            throw Error.householdKeyUnavailable
        }
        return try BlobCipher.open(ciphertext: ciphertext, key: key, kind: .document, householdId: householdId, recordId: documentId)
    }

    /// Fix round 1 item M1 (security review): `decryptedData`, plus the one check the brief
    /// requires at "every decrypt site: display and extraction" - the decrypted plaintext's own
    /// SHA-256 must match `expectedSHA256` (the document's own committed `sha256`), or this
    /// throws `.hashMismatch` instead of handing back unverified bytes. `nil` has the exact same
    /// meaning as `decryptedData`'s own `nil` (no local file yet); a hash check only makes sense
    /// once there is something to check.
    public func verifiedDecryptedData(householdId: UUID, documentId: UUID, expectedSHA256: String) throws -> Data? {
        guard let plaintext = try decryptedData(householdId: householdId, documentId: documentId) else { return nil }
        guard Self.sha256Hex(plaintext) == expectedSHA256 else { throw Error.hashMismatch }
        return plaintext
    }

    /// A corrupt file is kept encrypted, even after an upload. A missing
    /// key, key conflict or other read failure never moves the bytes.
    /// The pending flag remains for source compatibility only.
    public func displayOutcome(householdId: UUID, documentId: UUID, expectedSHA256: String, isPendingUpload _: Bool) -> DocumentDisplayOutcome {
        let local = ProtectedBlob(url: fileURL(documentId: documentId))
        let initial = local.position
        guard initial != .absent else { return .downloading }
        do {
            guard let data = try verifiedDecryptedData(householdId: householdId, documentId: documentId, expectedSHA256: expectedSHA256) else {
                return .downloading
            }
            return .data(data)
        } catch Error.householdKeyUnavailable {
            return .downloading
        } catch BlobCipher.Error.decryptionFailed {
            try? local.quarantine(initial)
            return .couldNotOpen
        } catch Error.hashMismatch {
            try? local.quarantine(initial)
            return .couldNotOpen
        } catch {
            // A key-store error this type doesn't itself throw as `.householdKeyUnavailable`
            // (`KeychainError`, `HouseholdKeyConflict`) or anything else unanticipated: reported,
            // but the file is never touched - it may be the only copy anywhere, and the
            // underlying problem (a transient Keychain failure, a conflict the owner hasn't
            // resolved yet) may simply clear up on its own.
            return .couldNotOpen
        }
    }

    /// Explicit removal includes all protected copies at this address.
    public func purgeLocalFile(documentId: UUID) throws {
        try ProtectedBlob(url: fileURL(documentId: documentId)).purge()
    }

    public func quarantineLocalFile(documentId: UUID) throws {
        let local = ProtectedBlob(url: fileURL(documentId: documentId))
        try local.quarantine(local.position)
    }

    public func removeAllLocalFiles() throws {
        try ProtectedBlob.removeAll(in: directory)
    }

    /// Fix round 1 item L3: `.atomic` (never a half-written file another reader could observe)
    /// alongside the existing `.completeFileProtection`.
    private func write(_ data: Data, documentId: UUID) throws {
        try ProtectedBlob(url: fileURL(documentId: documentId)).write(data)
    }
}

/// `DocumentBlobStore.displayOutcome`'s result - `Data` only in the success case, so a failure or
/// an in-progress download never carries stale bytes alongside it.
public enum DocumentDisplayOutcome: Sendable, Equatable {
    case data(Data)
    case downloading
    case couldNotOpen
}

extension DocumentBlobStore {
    func custodyStatus(_ asset: CustodyFile) -> CustodyFileStatus {
        guard asset.kind == .document else { return .unreadable }
        return CustodyFileReader.check(asset, url: fileURL(documentId: asset.subject), keys: keyStore)
    }
}
