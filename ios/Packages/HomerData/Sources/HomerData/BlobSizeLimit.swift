import Foundation

/// Fix round 1 item L1 (security review): the size limit applied to a CloudKit blob/document
/// asset *before* it's ever read into memory - `CloudKitSyncTransport.consumeBlob`/
/// `consumeDocumentBlob` (metadata-only, via `URLResourceValues.fileSizeKey`, checked ahead of
/// the read) and `HouseholdSyncer.consumeBlobCiphertext`/`consumeDocumentBlobCiphertext` (the
/// ciphertext's own `Data.count`, already in memory by then - a second check that also covers
/// any transport that hands over `Data` directly with no file to check first) both apply the
/// same limit the same way: the committed plaintext `byteCount` when it's known (the live
/// capture/document this ciphertext belongs to), or `DocumentInbox.maxFileSizeBytes` otherwise
/// (the "blob arrived before its event" race, where nothing committed yet names a smaller real
/// size) - plus `gcmOverheadBytes` either way, matching exactly what `BlobCipher.seal` adds over
/// the plaintext.
///
/// Without this, a buggy or compromised device on the account (or, from Phase 5, a share
/// participant) writing an oversized asset would have every other device load it whole inside
/// the `CKSyncEngine` delegate callback and get killed for memory, repeatedly.
public enum BlobSizeLimit {
    /// `BlobCipher.seal`'s own fixed overhead over the plaintext: a 12-byte AES-GCM nonce plus a
    /// 16-byte authentication tag in the combined representation.
    public static let gcmOverheadBytes = 28

    public static func maxCiphertextBytes(knownPlaintextByteCount: Int?) -> Int {
        let ceiling = DocumentInbox.maxFileSizeBytes
        guard let count = knownPlaintextByteCount else { return ceiling + gcmOverheadBytes }
        guard (0...ceiling).contains(count) else { return 0 }
        return count + gcmOverheadBytes
    }
}
