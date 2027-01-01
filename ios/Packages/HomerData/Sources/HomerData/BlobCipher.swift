import CryptoKit
import Foundation

/// Encrypts and decrypts blobs with AES-GCM, using only CryptoKit - no hand-rolled crypto
/// (docs/briefs/phase-1c-capture-and-encrypted-blobs.md; generalized to documents in
/// docs/briefs/phase-1b-ios-quote-flow.md).
///
/// Each blob gets a fresh random nonce (CryptoKit's `AES.GCM.seal` generates one whenever none
/// is supplied, as here) and AAD binding the ciphertext to exactly one household and record, so
/// a ciphertext can't be swapped onto a different record's metadata, a different household, or
/// even a *different kind of record*, even by someone holding the right key. The combined
/// representation (nonce + ciphertext + authentication tag) is what `CaptureBlobStore`/
/// `DocumentBlobStore` write to disk and upload, so there is nothing extra to track alongside
/// it. Both a wrong key and a wrong AAD fail the same way: AES-GCM's authentication tag covers
/// both, so `open` throws `.decryptionFailed` for either without this type having to tell them
/// apart.
public enum BlobCipher {
    /// Which kind of record a blob belongs to - each gets its own AAD *domain*, not just its own
    /// id, so a capture's ciphertext can never be mistaken for a document's even if the two ever
    /// collided on id (docs/briefs/phase-1b-ios-quote-flow.md: "Generalize it for documents with
    /// a distinct, versioned AAD domain"). `capture`'s domain string is unchanged from before
    /// this type had a `BlobKind` at all (Fix round 1 item 10's original `homer.blob.v1`) -
    /// every already-encrypted capture blob must keep decrypting exactly as it did.
    public enum BlobKind: Sendable {
        case capture
        case document

        var aadDomain: String {
            switch self {
            case .capture: return "homer.blob.v1"
            case .document: return "homer.doc.v1"
            }
        }
    }

    public enum Error: Swift.Error, Equatable, Sendable {
        /// Covers both "the key is wrong" and "the AAD (household/record) is wrong" - and any
        /// other way `AES.GCM.open` can fail - deliberately without detail: the underlying
        /// `CryptoKitError` is never surfaced, so nothing about the key or the plaintext can leak
        /// through an error message or test/log output.
        case decryptionFailed
    }

    public static func seal(plaintext: Data, key: SymmetricKey, kind: BlobKind, householdId: UUID, recordId: UUID) throws -> Data {
        let sealedBox = try AES.GCM.seal(plaintext, using: key, authenticating: aad(kind: kind, householdId: householdId, recordId: recordId))
        guard let combined = sealedBox.combined else {
            // `combined` is only `nil` for a non-standard 12-byte nonce; `seal` generated the
            // nonce itself here, which is always the standard size.
            throw Error.decryptionFailed
        }
        return combined
    }

    public static func open(ciphertext: Data, key: SymmetricKey, kind: BlobKind, householdId: UUID, recordId: UUID) throws -> Data {
        do {
            let sealedBox = try AES.GCM.SealedBox(combined: ciphertext)
            return try AES.GCM.open(sealedBox, using: key, authenticating: aad(kind: kind, householdId: householdId, recordId: recordId))
        } catch {
            throw Error.decryptionFailed
        }
    }

    /// Fix round 1 item 10: versioned per kind (`homer.blob.v1`, `homer.doc.v1`), so a future AAD
    /// format change can tell ciphertext made under the old one apart from the new, instead of
    /// both silently failing to open the same way a wrong key or wrong household/record id
    /// already does. Pre-release, so changed in place rather than carrying a migration for the
    /// captures any existing test fixture holds.
    private static func aad(kind: BlobKind, householdId: UUID, recordId: UUID) -> Data {
        Data("\(kind.aadDomain)|\(householdId.uuidString)|\(recordId.uuidString)".utf8)
    }
}
