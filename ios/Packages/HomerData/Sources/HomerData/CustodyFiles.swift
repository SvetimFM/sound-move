import CryptoKit
import Foundation
import HomerDomain

/// Status of the saved bytes at the time of this check only. A failed
/// decryption is not evidence of why a file is unavailable.
public enum CustodyFileStatus: String, CaseIterable, Equatable, Sendable {
    case matches, missing, locked, different, unreadable, changed
    public var title: String {
        switch self {
        case .matches: "Saved bytes match"
        case .missing: "No copy on this device"
        case .locked: "Household key unavailable"
        case .different: "Different size or contents"
        case .unreadable: "Couldn’t read or open file"
        case .changed: "Changed during check"
        }
    }
    public var guidance: String {
        switch self {
        case .matches: "Matches the digest of the saved copy. A photo may have been resized when saved."
        case .missing: "Check the original device or wait for sync. No download was requested."
        case .locked: "Check device access and the household’s sync status."
        case .different: "Keep your originals. Compare the saved file and entry before using this as evidence."
        case .unreadable: "Check device access and the original file. Nothing was removed or replaced."
        case .changed: "Try again when the files have stopped changing."
        }
    }
}

/// Same saved-byte checks for the handoff record, the live projection
/// and a prospective replacement. This type never calls a transport.
struct BlobDescriptor: Sendable, Equatable {
    let household: UUID
    let subject: UUID
    let kind: BlobCipher.BlobKind
    let count: Int
    let digest: String

    init(_ file: CustodyFile) {
        household = file.household
        subject = file.subject
        kind = file.kind == .document ? .document : .capture
        count = file.bytes
        digest = file.digest.lowercased()
    }

    init(_ file: OriginalFile) {
        household = file.id.household
        subject = file.id.subject
        kind = file.id.document ? .document : .capture
        count = file.bytes
        digest = file.digest.lowercased()
    }

    init(_ photo: CaptureProjection) {
        household = photo.householdId
        subject = photo.id
        kind = .capture
        count = photo.byteCount
        digest = photo.sha256.lowercased()
    }

    init(_ document: DocumentProjection) {
        household = document.householdId
        subject = document.id
        kind = .document
        count = document.byteCount
        digest = document.sha256.lowercased()
    }

    var expectedSize: Int { BlobSizeLimit.maxCiphertextBytes(knownPlaintextByteCount: count) }

    var valid: Bool {
        (1...DocumentInbox.maxFileSizeBytes).contains(count) && digest.utf8.count == 64
            && digest.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    func matches(_ plain: Data) -> Bool {
        valid && plain.count == count && DocumentBlobStore.sha256Hex(plain) == digest
    }

    func verify(_ encrypted: Data, key: SymmetricKey) throws -> Bool {
        guard valid, encrypted.count == expectedSize else { return false }
        return try matches(
            BlobCipher.open(
                ciphertext: encrypted, key: key, kind: kind,
                householdId: household, recordId: subject))
    }

    /// Bounded, read-only, local. No key creation or quarantine.
    func check(url: URL, keys: any HouseholdKeyStoring) -> CustodyFileStatus {
        guard valid else { return .unreadable }
        let local = ProtectedBlob(url: url)
        switch local.position {
        case .inaccessible: return .unreadable
        case .absent: return .missing
        case .active(let initial):
            guard initial.size == expectedSize else { return .different }
            do {
                let source = try SharedQueue.CheckedFile(url, cap: expectedSize)
                guard source.stamp == initial else { return .changed }
                guard let key = try? keys.loadKey(householdId: household) else { return .locked }
                let matches = try verify(source.contents(), key: key)
                guard local.position == .active(initial) else { return .changed }
                return matches ? .matches : .different
            } catch MessageInputError.stale {
                return .changed
            } catch {
                return local.position == .active(initial) ? .unreadable : .changed
            }
        }
    }
}

enum CustodyFileReader {
    static func check(_ asset: CustodyFile, url: URL, keys: any HouseholdKeyStoring) -> CustodyFileStatus {
        BlobDescriptor(asset).check(url: url, keys: keys)
    }
}

/// No media, names or source hashes in a report. Only a transient check
/// against the exact live trail that was visible when the user asked.
public struct CustodyFileReport: Equatable, Sendable {
    public let checkedAt: Date
    private let reference: String
    private let results: [UUID: CustodyFileStatus]
    public var count: Int { results.count }
    public func count(_ state: CustodyFileStatus) -> Int { results.values.filter { $0 == state }.count }
    public var summary: String {
        if count == 1 { return count(.matches) == 1 ? "Saved file matches" : "Check the saved file" }
        return "\(count(.matches)) of \(count) saved files match"
    }
    public func result(_ entry: CustodyTrail.Entry, in trail: CustodyTrail) -> CustodyFileStatus? {
        guard trail.reference == reference, entry.file != nil else { return nil }
        return results[entry.id]
    }
    public func applies(to trail: CustodyTrail) -> Bool { trail.reference == reference }

    @concurrent public static func check(
        _ trail: CustodyTrail, store: HouseholdStore, captures: CaptureBlobStore, documents: DocumentBlobStore,
        progress: @Sendable (Int, Int) async -> Void = { _, _ in }
    ) async throws -> Self {
        let files = trail.files
        guard let reference = trail.reference, !files.isEmpty else { throw MoveInputError.reference }
        func validate() throws {
            try Task.checkCancellation()
            let current = try store.custodyTrail(move: trail.move, household: trail.household)
            guard current.reference == reference, current.files == files else { throw MoveInputError.reference }
        }
        func url(_ asset: CustodyFile) -> URL {
            asset.kind == .document
                ? documents.fileURL(documentId: asset.subject) : captures.fileURL(captureId: asset.subject)
        }
        try validate()
        var results = [UUID: CustodyFileStatus]()
        var stamps = [UUID: SharedQueue.Stamp]()
        for file in files {
            try Task.checkCancellation()
            let initial = try? SharedQueue.Stamp.regular(at: url(file))
            // Limit memory use to one file even for a large household.
            let status = autoreleasepool {
                file.kind == .document ? documents.custodyStatus(file) : captures.custodyStatus(file)
            }
            stamps[file.eventID] = initial
            results[file.eventID] = status
            await progress(results.count, files.count)
        }
        try validate()
        for file in files {
            try Task.checkCancellation()
            guard (try? SharedQueue.Stamp.regular(at: url(file))) == stamps[file.eventID]
            else {
                results[file.eventID] = .changed
                continue
            }
        }
        return Self(checkedAt: Date(), reference: reference, results: results)
    }
}
