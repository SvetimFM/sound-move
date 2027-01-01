import CryptoKit
import Foundation
import Testing

@testable import HomerData

/// AES-GCM round trip, and the failure modes the brief calls out explicitly: a wrong key, a
/// wrong AAD (docs/briefs/phase-1c-capture-and-encrypted-blobs.md exit criteria), and - since
/// Phase 1b-iOS generalized this to two blob kinds - a wrong *kind* even with everything else
/// matching (docs/briefs/phase-1b-ios-quote-flow.md: "a distinct, versioned AAD domain"). All are
/// rejected by CryptoKit's own authentication tag check - `BlobCipher` adds no logic of its own
/// to tell them apart, which is the point: there is nothing hand-rolled to get wrong.
@Test func sealThenOpenRoundTripsThePlaintext() throws {
    let key = SymmetricKey(size: .bits256)
    let householdId = UUID()
    let captureId = UUID()
    let plaintext = Data("a very convincing photo of a couch".utf8)

    let ciphertext = try BlobCipher.seal(plaintext: plaintext, key: key, kind: .capture, householdId: householdId, recordId: captureId)
    let opened = try BlobCipher.open(ciphertext: ciphertext, key: key, kind: .capture, householdId: householdId, recordId: captureId)

    #expect(opened == plaintext)
}

@Test func documentKindRoundTripsThePlaintextToo() throws {
    let key = SymmetricKey(size: .bits256)
    let householdId = UUID()
    let documentId = UUID()
    let plaintext = Data("%PDF-1.7 a very convincing moving quote".utf8)

    let ciphertext = try BlobCipher.seal(plaintext: plaintext, key: key, kind: .document, householdId: householdId, recordId: documentId)
    let opened = try BlobCipher.open(ciphertext: ciphertext, key: key, kind: .document, householdId: householdId, recordId: documentId)

    #expect(opened == plaintext)
}

@Test func ciphertextIsNotThePlaintext() throws {
    let key = SymmetricKey(size: .bits256)
    let plaintext = Data("a very convincing photo of a couch".utf8)
    let ciphertext = try BlobCipher.seal(plaintext: plaintext, key: key, kind: .capture, householdId: UUID(), recordId: UUID())
    #expect(ciphertext != plaintext)
}

@Test func openFailsWithTheWrongKey() throws {
    let householdId = UUID()
    let captureId = UUID()
    let ciphertext = try BlobCipher.seal(
        plaintext: Data("secret".utf8), key: SymmetricKey(size: .bits256), kind: .capture, householdId: householdId, recordId: captureId,
    )

    let wrongKey = SymmetricKey(size: .bits256)
    #expect(throws: BlobCipher.Error.decryptionFailed) {
        try BlobCipher.open(ciphertext: ciphertext, key: wrongKey, kind: .capture, householdId: householdId, recordId: captureId)
    }
}

@Test func openFailsWithTheWrongCaptureId() throws {
    let key = SymmetricKey(size: .bits256)
    let householdId = UUID()
    let ciphertext = try BlobCipher.seal(plaintext: Data("secret".utf8), key: key, kind: .capture, householdId: householdId, recordId: UUID())

    #expect(throws: BlobCipher.Error.decryptionFailed) {
        // A different recordId changes the AAD, even though it's the same key and household -
        // proving the ciphertext can't be swapped onto a different record's metadata.
        try BlobCipher.open(ciphertext: ciphertext, key: key, kind: .capture, householdId: householdId, recordId: UUID())
    }
}

@Test func openFailsWithTheWrongHouseholdId() throws {
    let key = SymmetricKey(size: .bits256)
    let captureId = UUID()
    let ciphertext = try BlobCipher.seal(plaintext: Data("secret".utf8), key: key, kind: .capture, householdId: UUID(), recordId: captureId)

    #expect(throws: BlobCipher.Error.decryptionFailed) {
        try BlobCipher.open(ciphertext: ciphertext, key: key, kind: .capture, householdId: UUID(), recordId: captureId)
    }
}

@Test func openFailsWithTheWrongKindEvenWhenHouseholdAndRecordIdMatch() throws {
    let key = SymmetricKey(size: .bits256)
    let householdId = UUID()
    let recordId = UUID()
    let ciphertext = try BlobCipher.seal(plaintext: Data("secret".utf8), key: key, kind: .capture, householdId: householdId, recordId: recordId)

    #expect(throws: BlobCipher.Error.decryptionFailed) {
        // Same key, same household, same id - only the *kind* differs ("homer.blob.v1" vs
        // "homer.doc.v1"), which must still be enough to fail: a capture's ciphertext can never
        // be mistaken for a document's, even on a UUID collision.
        try BlobCipher.open(ciphertext: ciphertext, key: key, kind: .document, householdId: householdId, recordId: recordId)
    }
}

@Test func openFailsOnTamperedCiphertext() throws {
    let key = SymmetricKey(size: .bits256)
    let householdId = UUID()
    let captureId = UUID()
    var ciphertext = try BlobCipher.seal(plaintext: Data("secret".utf8), key: key, kind: .capture, householdId: householdId, recordId: captureId)
    ciphertext[ciphertext.count - 1] ^= 0xFF  // flip a bit in the authentication tag

    #expect(throws: BlobCipher.Error.decryptionFailed) {
        try BlobCipher.open(ciphertext: ciphertext, key: key, kind: .capture, householdId: householdId, recordId: captureId)
    }
}

@Test func sealUsesAFreshNonceEveryTime() throws {
    let key = SymmetricKey(size: .bits256)
    let householdId = UUID()
    let captureId = UUID()
    let plaintext = Data("same plaintext, every time".utf8)

    let first = try BlobCipher.seal(plaintext: plaintext, key: key, kind: .capture, householdId: householdId, recordId: captureId)
    let second = try BlobCipher.seal(plaintext: plaintext, key: key, kind: .capture, householdId: householdId, recordId: captureId)

    #expect(first != second)  // different nonce -> different ciphertext, even for identical input
    #expect(try BlobCipher.open(ciphertext: first, key: key, kind: .capture, householdId: householdId, recordId: captureId) == plaintext)
    #expect(try BlobCipher.open(ciphertext: second, key: key, kind: .capture, householdId: householdId, recordId: captureId) == plaintext)
}
