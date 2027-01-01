import CryptoKit
import Foundation
import Testing

@testable import HomerData

private func makeStore(keyStore: any HouseholdKeyStoring = InMemoryHouseholdKeyStore()) throws -> DocumentBlobStore {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    return try DocumentBlobStore(directory: directory, keyStore: keyStore)
}

@Test func processAndSaveHashesExactlyWhatItEncryptsAndStores() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let documentId = UUID()
    let pdfBytes = Data("%PDF-1.7 a moving quote, allegedly".utf8)

    let result = try blobStore.processAndSave(rawData: pdfBytes, householdId: householdId, documentId: documentId)

    let decrypted = try blobStore.decryptedData(householdId: householdId, documentId: documentId)!
    #expect(decrypted == pdfBytes)
    #expect(result.byteCount == pdfBytes.count)
    let expectedHash = SHA256.hash(data: pdfBytes).map { String(format: "%02x", $0) }.joined()
    #expect(result.sha256 == expectedHash)
}

@Test func documentEncryptAndSaveThenDecryptRoundTrips() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let documentId = UUID()
    let plaintext = Data("Smith Movers LLC quote, allegedly".utf8)

    try blobStore.encryptAndSave(plaintext: plaintext, householdId: householdId, documentId: documentId)

    #expect(blobStore.hasLocalFile(documentId: documentId))
    let decrypted = try blobStore.decryptedData(householdId: householdId, documentId: documentId)
    #expect(decrypted == plaintext)
}

@Test func decryptedDataReturnsNilWhenThereIsNoLocalFileYet() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)

    #expect(try blobStore.decryptedData(householdId: householdId, documentId: UUID()) == nil)
}

@Test func documentEncryptAndSaveThrowsWithoutAHouseholdKey() throws {
    let blobStore = try makeStore()
    #expect(throws: DocumentBlobStore.Error.householdKeyUnavailable) {
        try blobStore.encryptAndSave(plaintext: Data("secret".utf8), householdId: UUID(), documentId: UUID())
    }
}

@Test func documentSavedDownloadedCiphertextDoesNotRequireAKeyUntilDecrypting() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    let documentId = UUID()
    let key = SymmetricKey(size: .bits256)
    let plaintext = Data("delivered from the cloud".utf8)
    let ciphertext = try BlobCipher.seal(plaintext: plaintext, key: key, kind: .document, householdId: householdId, recordId: documentId)

    // No key in the store yet - saving ciphertext fetched from the cloud never requires one.
    let blobStore = try makeStore(keyStore: keyStore)
    try blobStore.saveDownloadedCiphertext(ciphertext, documentId: documentId)
    #expect(blobStore.hasLocalFile(documentId: documentId))

    // Decrypting still fails until the key arrives.
    #expect(throws: DocumentBlobStore.Error.householdKeyUnavailable) {
        try blobStore.decryptedData(householdId: householdId, documentId: documentId)
    }

    try keyStore.store(key, householdId: householdId)
    #expect(try blobStore.decryptedData(householdId: householdId, documentId: documentId) == plaintext)
}

@Test func purgeLocalFileIsIdempotent() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let documentId = UUID()
    try blobStore.encryptAndSave(plaintext: Data("x".utf8), householdId: householdId, documentId: documentId)

    try blobStore.purgeLocalFile(documentId: documentId)
    #expect(!blobStore.hasLocalFile(documentId: documentId))
    try blobStore.purgeLocalFile(documentId: documentId)  // second call: no-op, not an error
}

/// A document's blob never decrypts under `kind: .capture`, even with the same key/household/id
/// - proving `DocumentBlobStore` really is on the document AAD domain, not reusing the capture
/// one (docs/briefs/phase-1b-ios-quote-flow.md).
/// A tampered local file never decrypts, and never leaks a plaintext-shaped result - the
/// caller sees the thrown error, not corrupted bytes dressed up as the document (docs/briefs/
/// testflight-document-sync-and-household-setup.md "a mismatch or a decryption failure is
/// reported and never shown as the document").
@Test func decryptedDataThrowsOnATamperedLocalFileRatherThanReturningCorruptedBytes() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let documentId = UUID()
    try blobStore.encryptAndSave(plaintext: Data("the real quote".utf8), householdId: householdId, documentId: documentId)

    var tampered = try blobStore.loadCiphertext(documentId: documentId)!
    tampered[tampered.count - 1] ^= 0xFF
    try blobStore.saveDownloadedCiphertext(tampered, documentId: documentId)

    #expect(throws: BlobCipher.Error.decryptionFailed) {
        try blobStore.decryptedData(householdId: householdId, documentId: documentId)
    }
}

/// The wrong-AAD exit criterion at the `DocumentBlobStore` layer: ciphertext genuinely sealed
/// for a different document id must not decrypt under this one, even with the same key and
/// household - a ciphertext can't be moved onto another document's metadata.
@Test func decryptedDataThrowsWhenTheCiphertextWasSealedForADifferentDocumentId() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    let key = SymmetricKey(size: .bits256)
    try keyStore.store(key, householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let documentId = UUID()
    let otherDocumentId = UUID()
    let ciphertext = try BlobCipher.seal(plaintext: Data("belongs to the other document".utf8), key: key, kind: .document, householdId: householdId, recordId: otherDocumentId)
    try blobStore.saveDownloadedCiphertext(ciphertext, documentId: documentId)

    #expect(throws: BlobCipher.Error.decryptionFailed) {
        try blobStore.decryptedData(householdId: householdId, documentId: documentId)
    }
}

/// Fix round 1 item M1 (security review): seals *different* plaintext under the correct key,
/// AAD and document id (not a tampered byte, not a wrong AAD - a correctly, deliberately sealed
/// blob for a different plaintext, the one case `BlobCipher`'s AES-GCM authentication can never
/// catch on its own) and expects `verifiedDecryptedData` to throw `.hashMismatch` rather than
/// hand back content that doesn't match what `document.received` committed.
@Test func verifiedDecryptedDataThrowsHashMismatchWhenTheCorrectlySealedPlaintextDoesNotMatchTheCommittedHash() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    let key = SymmetricKey(size: .bits256)
    try keyStore.store(key, householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let documentId = UUID()

    let realPlaintext = Data("the real quote, $2,450.00".utf8)
    let expectedSHA256 = DocumentBlobStore.sha256Hex(realPlaintext)

    // Correctly sealed - right key, right AAD domain, right household and document id - just for
    // *different* content than what was actually committed.
    let substitutedPlaintext = Data("a different quote entirely, $99.00".utf8)
    let ciphertext = try BlobCipher.seal(plaintext: substitutedPlaintext, key: key, kind: .document, householdId: householdId, recordId: documentId)
    try blobStore.saveDownloadedCiphertext(ciphertext, documentId: documentId)

    // Plain `decryptedData` has no way to tell this apart from the real content - it decrypts
    // and authenticates cleanly.
    #expect(try blobStore.decryptedData(householdId: householdId, documentId: documentId) == substitutedPlaintext)

    #expect(throws: DocumentBlobStore.Error.hashMismatch) {
        try blobStore.verifiedDecryptedData(householdId: householdId, documentId: documentId, expectedSHA256: expectedSHA256)
    }
}

@Test func verifiedDecryptedDataReturnsThePlaintextWhenTheHashMatches() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let documentId = UUID()
    let plaintext = Data("the real quote".utf8)
    try blobStore.encryptAndSave(plaintext: plaintext, householdId: householdId, documentId: documentId)

    let result = try blobStore.verifiedDecryptedData(householdId: householdId, documentId: documentId, expectedSHA256: DocumentBlobStore.sha256Hex(plaintext))
    #expect(result == plaintext)
}

@Test func verifiedDecryptedDataReturnsNilWhenThereIsNoLocalFileYet() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)

    #expect(try blobStore.verifiedDecryptedData(householdId: householdId, documentId: UUID(), expectedSHA256: "irrelevant") == nil)
}

// --- displayOutcome (fix round 1 items M1/L3) -------------------------------------------------

@Test func displayOutcomeIsDownloadingWhenThereIsNoLocalFileYet() throws {
    let blobStore = try makeStore()
    #expect(blobStore.displayOutcome(householdId: UUID(), documentId: UUID(), expectedSHA256: "irrelevant", isPendingUpload: false) == .downloading)
}

@Test func displayOutcomeIsDownloadingWhenTheFileExistsButTheHouseholdKeyHasNotArrivedYet() throws {
    let blobStore = try makeStore()
    let householdId = UUID()
    let documentId = UUID()
    let key = SymmetricKey(size: .bits256)
    let plaintext = Data("delivered from the cloud".utf8)
    let ciphertext = try BlobCipher.seal(plaintext: plaintext, key: key, kind: .document, householdId: householdId, recordId: documentId)
    try blobStore.saveDownloadedCiphertext(ciphertext, documentId: documentId)

    // No key yet - this must read as "still resolving itself," never a user-visible failure, and
    // must never purge the (perfectly good) local file.
    #expect(
        blobStore.displayOutcome(householdId: householdId, documentId: documentId, expectedSHA256: DocumentBlobStore.sha256Hex(plaintext), isPendingUpload: false)
            == .downloading
    )
    #expect(blobStore.hasLocalFile(documentId: documentId))
}

/// Fix round 2 (N2, security re-review): a key-store error that is neither `.householdKeyUnavailable`
/// nor a genuine cipher/hash failure - the sticky household-key conflict `HouseholdKeyConflict`,
/// recoverable once the owner resolves it - must report `.couldNotOpen` without ever touching the
/// local file. Round 1's fix purged on *any* error reaching `displayOutcome`'s catch-all, which
/// would have destroyed this file; this is the test that fails on that version.
@Test func displayOutcomeNeverPurgesOnAHouseholdKeyConflictRatherThanADecryptFailure() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    let documentId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    // Written while the key is still conflict-free - matches the real sequence (a document
    // imported normally, the conflict only appearing afterward).
    try blobStore.encryptAndSave(plaintext: Data("the real quote".utf8), householdId: householdId, documentId: documentId)

    // A second, different key for the same household flips the store's own sticky conflict
    // marker - every later `loadKey` throws `HouseholdKeyConflict` until the household is
    // deleted.
    #expect(throws: HouseholdKeyConflict.self) {
        try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    }

    let outcome = blobStore.displayOutcome(
        householdId: householdId, documentId: documentId, expectedSHA256: "irrelevant", isPendingUpload: false,
    )
    #expect(outcome == .couldNotOpen)
    #expect(blobStore.hasLocalFile(documentId: documentId))  // never purged - this device may be the only copy
}

@Test func displayOutcomeReturnsDataWhenTheHashVerifies() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let documentId = UUID()
    let plaintext = Data("the real quote".utf8)
    try blobStore.encryptAndSave(plaintext: plaintext, householdId: householdId, documentId: documentId)

    let outcome = blobStore.displayOutcome(householdId: householdId, documentId: documentId, expectedSHA256: DocumentBlobStore.sha256Hex(plaintext), isPendingUpload: false)
    guard case .data(let data) = outcome else {
        Issue.record("expected .data, got \(outcome)")
        return
    }
    #expect(data == plaintext)
}

/// Even an earlier successful upload cannot guarantee another copy.
@Test func displayOutcomePreservesCiphertextOnAHashMismatchAfterUpload() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    let key = SymmetricKey(size: .bits256)
    try keyStore.store(key, householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let documentId = UUID()
    let substitutedPlaintext = Data("not the real content".utf8)
    let ciphertext = try BlobCipher.seal(plaintext: substitutedPlaintext, key: key, kind: .document, householdId: householdId, recordId: documentId)
    try blobStore.saveDownloadedCiphertext(ciphertext, documentId: documentId)

    let outcome = blobStore.displayOutcome(householdId: householdId, documentId: documentId, expectedSHA256: String(repeating: "a", count: 64), isPendingUpload: false)
    #expect(outcome == .couldNotOpen)
    #expect(!blobStore.hasLocalFile(documentId: documentId))
    let kept = blobStore.fileURL(documentId: documentId).appendingPathExtension("quarantined")
    #expect(try Data(contentsOf: kept) == ciphertext)
}

@Test func displayOutcomePreservesTamperedCiphertextAfterUpload() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let documentId = UUID()
    try blobStore.encryptAndSave(plaintext: Data("the real quote".utf8), householdId: householdId, documentId: documentId)
    var tampered = try blobStore.loadCiphertext(documentId: documentId)!
    tampered[tampered.count - 1] ^= 0xFF
    try blobStore.saveDownloadedCiphertext(tampered, documentId: documentId)

    let outcome = blobStore.displayOutcome(householdId: householdId, documentId: documentId, expectedSHA256: "irrelevant", isPendingUpload: false)
    #expect(outcome == .couldNotOpen)
    #expect(!blobStore.hasLocalFile(documentId: documentId))
    let kept = blobStore.fileURL(documentId: documentId).appendingPathExtension("quarantined")
    #expect(try Data(contentsOf: kept) == tampered)
}

/// Fix round 2 (N2, security re-review): the fix this review actually asked for - a blob this
/// device has not finished uploading yet is the *only* copy anywhere, so a genuine hash mismatch
/// must never purge it outright. This is the test that fails on round 1's version (which purged
/// unconditionally on any error).
@Test func displayOutcomeQuarantinesRatherThanPurgesAHashMismatchWhilePendingUpload() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    let key = SymmetricKey(size: .bits256)
    try keyStore.store(key, householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let documentId = UUID()
    let substitutedPlaintext = Data("not the real content".utf8)
    let ciphertext = try BlobCipher.seal(plaintext: substitutedPlaintext, key: key, kind: .document, householdId: householdId, recordId: documentId)
    try blobStore.saveDownloadedCiphertext(ciphertext, documentId: documentId)

    let outcome = blobStore.displayOutcome(householdId: householdId, documentId: documentId, expectedSHA256: String(repeating: "a", count: 64), isPendingUpload: true)
    #expect(outcome == .couldNotOpen)
    #expect(!blobStore.hasLocalFile(documentId: documentId))  // no longer at the active path...
    let quarantinedURL = blobStore.fileURL(documentId: documentId).appendingPathExtension("quarantined")
    #expect(FileManager.default.fileExists(atPath: quarantinedURL.path))  // ...but the bytes are still on disk.
}

/// Same guarantee for a decryption failure (tampered ciphertext) rather than a hash mismatch.
@Test func displayOutcomeQuarantinesRatherThanPurgesATamperedCiphertextWhilePendingUpload() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let documentId = UUID()
    try blobStore.encryptAndSave(plaintext: Data("the real quote".utf8), householdId: householdId, documentId: documentId)
    var tampered = try blobStore.loadCiphertext(documentId: documentId)!
    tampered[tampered.count - 1] ^= 0xFF
    try blobStore.saveDownloadedCiphertext(tampered, documentId: documentId)

    let outcome = blobStore.displayOutcome(householdId: householdId, documentId: documentId, expectedSHA256: "irrelevant", isPendingUpload: true)
    #expect(outcome == .couldNotOpen)
    #expect(!blobStore.hasLocalFile(documentId: documentId))
    let quarantinedURL = blobStore.fileURL(documentId: documentId).appendingPathExtension("quarantined")
    #expect(FileManager.default.fileExists(atPath: quarantinedURL.path))
}

@Test func quarantineLocalFileIsIdempotent() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let documentId = UUID()
    try blobStore.encryptAndSave(plaintext: Data("x".utf8), householdId: householdId, documentId: documentId)

    try blobStore.quarantineLocalFile(documentId: documentId)
    #expect(!blobStore.hasLocalFile(documentId: documentId))
    try blobStore.quarantineLocalFile(documentId: documentId)  // second call: no-op, not an error - no file left to rename
}

@Test func documentBlobStoreRemoveAllLocalFilesWipesEveryFileRegardlessOfId() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let trackedId = UUID()
    let orphanId = UUID()  // never referenced by any projection - the case per-id enumeration would miss.
    try blobStore.encryptAndSave(plaintext: Data("tracked".utf8), householdId: householdId, documentId: trackedId)
    try blobStore.encryptAndSave(plaintext: Data("orphan".utf8), householdId: householdId, documentId: orphanId)

    try blobStore.removeAllLocalFiles()

    #expect(!blobStore.hasLocalFile(documentId: trackedId))
    #expect(!blobStore.hasLocalFile(documentId: orphanId))
}

@Test func aDocumentBlobNeverDecryptsUnderTheCaptureKind() throws {
    let key = SymmetricKey(size: .bits256)
    let householdId = UUID()
    let id = UUID()
    let ciphertext = try BlobCipher.seal(plaintext: Data("secret".utf8), key: key, kind: .document, householdId: householdId, recordId: id)

    #expect(throws: BlobCipher.Error.decryptionFailed) {
        try BlobCipher.open(ciphertext: ciphertext, key: key, kind: .capture, householdId: householdId, recordId: id)
    }
}
