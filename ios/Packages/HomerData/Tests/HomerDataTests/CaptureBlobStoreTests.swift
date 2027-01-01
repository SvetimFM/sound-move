import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import HomerData

private func makeStore(keyStore: any HouseholdKeyStoring = InMemoryHouseholdKeyStore()) throws -> CaptureBlobStore {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    return try CaptureBlobStore(directory: directory, keyStore: keyStore)
}

/// A JPEG big enough that `CaptureImagePipeline.process` actually downsamples it, so a test can
/// tell "hashed the stored (downsampled) plaintext" apart from "hashed the raw input".
private func makeRawPhotoData(width: Int = 3000, height: Int = 2000) -> Data {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
    )!
    context.setFillColor(CGColor(red: 0.3, green: 0.6, blue: 0.3, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let image = context.makeImage()!

    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
    return data as Data
}

/// "The SHA-256 covers the stored plaintext image bytes" (docs/briefs/
/// phase-1c-capture-and-encrypted-blobs.md): the hash `processAndSave` reports must match the
/// *downsampled* bytes it actually saved and later decrypts back - not the raw bytes handed in,
/// which `CaptureImagePipeline.process` never stores anywhere.
@Test func processAndSaveHashesTheStoredPlaintextNotTheRawInput() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let captureId = UUID()

    let rawPhotoData = makeRawPhotoData()
    let rawHashHex = SHA256.hash(data: rawPhotoData).map { String(format: "%02x", $0) }.joined()

    let result = try blobStore.processAndSave(rawImageData: rawPhotoData, householdId: householdId, captureId: captureId)

    #expect(result.sha256 != rawHashHex)  // the raw camera bytes are never what gets hashed

    let storedPlaintext = try blobStore.decryptedImageData(householdId: householdId, captureId: captureId)!
    let storedHashHex = SHA256.hash(data: storedPlaintext).map { String(format: "%02x", $0) }.joined()
    #expect(result.sha256 == storedHashHex)  // but the actual stored (downsampled) bytes are
    #expect(result.byteCount == storedPlaintext.count)
}

@Test func encryptAndSaveThenDecryptRoundTrips() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let captureId = UUID()
    let plaintext = Data("the living room, allegedly".utf8)

    try blobStore.encryptAndSave(plaintext: plaintext, householdId: householdId, captureId: captureId)

    #expect(blobStore.hasLocalFile(captureId: captureId))
    let decrypted = try blobStore.decryptedImageData(householdId: householdId, captureId: captureId)
    #expect(decrypted == plaintext)

    // What's on disk is ciphertext, not the plaintext image.
    let onDisk = try blobStore.loadCiphertext(captureId: captureId)
    #expect(onDisk != plaintext)
}

@Test func encryptAndSaveThrowsWithoutAHouseholdKey() throws {
    let blobStore = try makeStore()  // no key ever stored
    #expect(throws: CaptureBlobStore.Error.householdKeyUnavailable) {
        try blobStore.encryptAndSave(plaintext: Data("x".utf8), householdId: UUID(), captureId: UUID())
    }
}

/// "A device receives a blob before the key": downloaded ciphertext can be saved locally with
/// no key present at all, and only *decrypting* it fails until the key arrives - matching
/// `HouseholdSyncer`'s download step, which never requires the key up front.
@Test func savedDownloadedCiphertextDoesNotRequireAKeyUntilDecrypting() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    let captureId = UUID()

    let writer = try makeStore()
    let writerKeyStore = InMemoryHouseholdKeyStore()
    try writerKeyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let writerBlobStore = try makeStore(keyStore: writerKeyStore)
    try writerBlobStore.encryptAndSave(plaintext: Data("evidence".utf8), householdId: householdId, captureId: captureId)
    let ciphertext = try writerBlobStore.loadCiphertext(captureId: captureId)!
    _ = writer  // unused placeholder store, keeps intent obvious without an extra directory mix-up

    let readerBlobStore = try makeStore(keyStore: keyStore)  // reader's key store starts empty
    try readerBlobStore.saveDownloadedCiphertext(ciphertext, captureId: captureId)
    #expect(readerBlobStore.hasLocalFile(captureId: captureId))

    #expect(throws: CaptureBlobStore.Error.householdKeyUnavailable) {
        try readerBlobStore.decryptedImageData(householdId: householdId, captureId: captureId)
    }

    // The key arrives (as if `HouseholdSyncer` just fetched it) - now decryption succeeds using
    // the *same* already-downloaded ciphertext, with no further download needed.
    let key = try writerKeyStore.loadKey(householdId: householdId)!
    try keyStore.store(key, householdId: householdId)
    let decrypted = try readerBlobStore.decryptedImageData(householdId: householdId, captureId: captureId)
    #expect(decrypted == Data("evidence".utf8))
}

@Test func decryptedImageDataReturnsNilWhenNoLocalFileExistsYet() throws {
    let blobStore = try makeStore()
    #expect(try blobStore.decryptedImageData(householdId: UUID(), captureId: UUID()) == nil)
}

@Test func purgeLocalFileRemovesItAndIsIdempotent() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let captureId = UUID()
    try blobStore.encryptAndSave(plaintext: Data("x".utf8), householdId: householdId, captureId: captureId)
    #expect(blobStore.hasLocalFile(captureId: captureId))

    try blobStore.purgeLocalFile(captureId: captureId)
    #expect(!blobStore.hasLocalFile(captureId: captureId))

    try blobStore.purgeLocalFile(captureId: captureId)  // already gone - must not throw
}

/// Fix round 2 (N3, security re-review): `HouseholdStore.wipeLocalHouseholdCompletely` wipes
/// *every* file in the directory, not just the ones a specific list of capture ids names - this
/// is what catches an orphan (a blob that arrived before its event, or one left behind by a
/// capture already tombstoned locally) that a per-id enumeration via projections would miss.
@Test func removeAllLocalFilesWipesEveryFileRegardlessOfId() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeStore(keyStore: keyStore)
    let trackedId = UUID()
    let orphanId = UUID()
    try blobStore.encryptAndSave(plaintext: Data("tracked".utf8), householdId: householdId, captureId: trackedId)
    try blobStore.encryptAndSave(plaintext: Data("orphan".utf8), householdId: householdId, captureId: orphanId)

    try blobStore.removeAllLocalFiles()

    #expect(!blobStore.hasLocalFile(captureId: trackedId))
    #expect(!blobStore.hasLocalFile(captureId: orphanId))
}
