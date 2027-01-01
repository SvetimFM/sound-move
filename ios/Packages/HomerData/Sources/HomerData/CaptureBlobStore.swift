import CryptoKit
import Foundation
import HomerContracts
import HomerDomain

/// Local, on-disk storage for captures' encrypted blobs: the ciphertext files themselves
/// (Application Support by default, complete file protection) plus the encryption and
/// decryption around them. Deliberately knows nothing about the database or the network -
/// `HouseholdStore` tracks each blob's sync state, and `HouseholdSyncer` drives uploads and
/// downloads against a `SyncTransport` (docs/briefs/phase-1c-capture-and-encrypted-blobs.md).
public final class CaptureBlobStore: Sendable {
    private let directory: URL
    private let keyStore: any HouseholdKeyStoring

    public enum Error: Swift.Error, Equatable, Sendable {
        /// This device does not have the household's key yet. Callers must never generate a new
        /// key to work around this - only the device that *creates* the household does that
        /// (`HouseholdKeyStoring.keyCreatingIfNeeded`); every other device gets it via
        /// `SyncTransport.downloadHouseholdKey`, since a second, different key for the same
        /// household would make every other device's existing blobs undecryptable.
        case householdKeyUnavailable
    }

    public init(directory: URL, keyStore: any HouseholdKeyStoring) throws {
        self.directory = directory
        self.keyStore = keyStore
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Application Support/CaptureBlobs - the default location for a real app (tests pass an
    /// isolated temporary directory instead).
    public static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("CaptureBlobs", isDirectory: true)
    }

    public func fileURL(captureId: UUID) -> URL {
        directory.appendingPathComponent(captureId.uuidString).appendingPathExtension("blob")
    }

    public func hasLocalFile(captureId: UUID) -> Bool {
        FileManager.default.fileExists(atPath: fileURL(captureId: captureId).path)
    }

    /// What `processAndSave` reports back, once the image has been downsampled, hashed and
    /// encrypted - everything `Commands.addCapture` needs that isn't already known to the caller.
    public struct ProcessedCapture: Sendable {
        public let mediaType: CaptureAddedMediaType
        public let widthPx: Int
        public let heightPx: Int
        public let byteCount: Int
        /// 64 lowercase hex characters: SHA-256 of the *stored* plaintext bytes (after
        /// downsampling, before encryption) - not of whatever raw bytes the camera or photo
        /// library handed in, so it verifies what the photo actually shows once decrypted,
        /// regardless of which device captured it.
        public let sha256: String
    }

    /// Runs the full capture pipeline in one place, so it is exercised (and testable) as one
    /// unit rather than split across this type and its caller: downsample and strip metadata
    /// (`CaptureImagePipeline`), hash the result, encrypt it and save it locally. Everything
    /// `Commands.addCapture` needs other than its identifiers comes back in the result.
    public func processAndSave(rawImageData: Data, householdId: UUID, captureId: UUID) throws -> ProcessedCapture {
        let processed = try CaptureImagePipeline.process(rawImageData)
        let sha256 = Self.sha256Hex(processed.imageData)
        try encryptAndSave(plaintext: processed.imageData, householdId: householdId, captureId: captureId)
        return ProcessedCapture(
            mediaType: processed.mediaType, widthPx: processed.widthPx, heightPx: processed.heightPx,
            byteCount: processed.imageData.count, sha256: sha256,
        )
    }

    /// Keep the prepared image off disk until the reviewed batch is ready.
    /// Use the same derivation, key and encryption as any other survey capture.
    func prepareGuidedFrame(_ frame: WalkthroughKeyframeBuffer.Keyframe, room: WalkthroughRoom,
                            context: CommandContext) throws -> GuidedMedia {
        try prepareHouseholdPhoto(
            bytes: frame.jpegData, frameID: frame.id, timestamp: frame.takenAt,
            household: room.room.householdId, home: room.room.homeId, room: room.room.id,
            move: room.moveID, point: .survey, context: context)
    }

    func prepareCartonPhoto(_ photo: CartonFrame, session: BoxPackingSession,
                            context: CommandContext) throws -> GuidedMedia {
        try prepareHouseholdPhoto(
            bytes: photo.data, frameID: photo.id, timestamp: photo.takenAt,
            household: session.box.householdId, home: session.box.homeId, room: session.box.roomId,
            move: session.moveID, point: .other, context: context)
    }

    func prepareHouseholdPhoto(bytes: Data, frameID: UUID, timestamp: Date, household owner: UUID,
                               home: UUID, room: UUID, move: UUID, point: CustodyPoint,
                               source: CaptureAddedSource = .camera, context: CommandContext) throws -> GuidedMedia {
        guard source == .camera || source == .photoLibrary else { throw PhotoReviewError.unreadable }
        guard let key = try keyStore.loadKey(householdId: owner) else { throw Error.householdKeyUnavailable }
        return try prepareProcessedPhoto(
            CaptureImagePipeline.process(bytes), key: key, frameID: frameID, timestamp: timestamp,
            household: owner, home: home, room: room, move: move, point: point, source: source, context: context)
    }

    func prepareRoomPhoto(_ draft: RoomPhotoDraft, in basis: WalkthroughRoom,
                          context: CommandContext) throws -> GuidedMedia {
        let room = basis.room
        guard let key = try keyStore.loadKey(householdId: room.householdId) else { throw GuidedIssue.missingKey }
        return try prepareProcessedPhoto(
            draft.encoded, key: key, frameID: draft.id, timestamp: context.occurredAt,
            household: room.householdId, home: room.homeId, room: room.id, move: basis.moveID,
            point: .survey, source: draft.source, context: context)
    }

    private func prepareProcessedPhoto(_ encoded: CaptureImagePipeline.ProcessedImage, key: SymmetricKey,
                                       frameID: UUID, timestamp: Date, household owner: UUID,
                                       home: UUID, room: UUID, move: UUID, point: CustodyPoint,
                                       source: CaptureAddedSource, context: CommandContext) throws -> GuidedMedia {
        let photoID = DeterministicID.derive(from: context.commandId, index: 0)
        let ciphertext = try BlobCipher.seal(plaintext: encoded.imageData, key: key, kind: .capture,
                                             householdId: owner, recordId: photoID)
        let events = try Commands.addCapture(householdId: owner, homeId: home, roomId: room,
            moveId: move, mediaType: encoded.mediaType, widthPx: encoded.widthPx, heightPx: encoded.heightPx,
            byteCount: encoded.imageData.count, sha256: Self.sha256Hex(encoded.imageData), takenAt: timestamp,
            custodyPoint: point, source: source, context: context)
        guard let event = events.first, event.streamId == photoID else { throw GuidedIssue.frame }
        return GuidedMedia(frameID: frameID, photo: event, sampleTime: timestamp, bytes: ciphertext)
    }

    /// Prepare selected measurements in memory. Publishing is owned by
    /// the same transaction as the local inventory review.
    func prepareRoomSurvey(_ summary: RoomPlanSummary, in basis: WalkthroughRoom,
                           context: CommandContext) throws -> GuidedMedia {
        try summary.validate()
        guard !summary.objects.isEmpty else { throw GuidedIssue.selection }
        let owner = basis.room.householdId
        guard let key = try keyStore.loadKey(householdId: owner) else { throw Error.householdKeyUnavailable }
        let id = DeterministicID.derive(from: context.commandId, index: 0)
        let data = try JSONEncoder().encode(summary)
        let sealed = try BlobCipher.seal(plaintext: data, key: key, kind: .capture, householdId: owner, recordId: id)
        let events = try Commands.addCapture(
            householdId: owner, homeId: basis.room.homeId, roomId: basis.room.id, moveId: basis.moveID,
            mediaType: .roomplanSummary, widthPx: nil, heightPx: nil, byteCount: data.count,
            sha256: Self.sha256Hex(data), takenAt: context.occurredAt, custodyPoint: .survey,
            source: .roomplanScan, context: context)
        guard events.count == 1, let event = events.first, event.streamId == id else { throw GuidedIssue.measurement }
        return GuidedMedia(frameID: id, photo: event, sampleTime: context.occurredAt, bytes: sealed)
    }

    /// A RoomPlan summary is data with no image dimensions.
    public struct ProcessedRoomPlanSummary: Sendable {
        public let byteCount: Int
        /// 64 lowercase hex characters: SHA-256 of the JSON-encoded `RoomPlanSummary` bytes
        /// (before encryption) - mirrors `ProcessedCapture.sha256`'s own doc comment.
        public let sha256: String
    }

    /// RoomPlan 1 (docs/briefs/roomplan-1-capture-per-room.md "Storage": "store the summary as a
    /// capture... encrypted with the existing blob path"): the same pipeline shape as
    /// `processAndSave` - encode, hash, encrypt, save - for a `RoomPlanSummary` instead of an
    /// image. JSON-encoding (not downsampling) is this type's own "process" step; everything
    /// after that is identical to a photo's own path, since `encryptAndSave` only ever sees plain
    /// `Data` and never knew the difference.
    public func processAndSaveRoomPlanSummary(_ summary: RoomPlanSummary, householdId: UUID, captureId: UUID) throws -> ProcessedRoomPlanSummary {
        let plaintext = try JSONEncoder().encode(summary)
        let sha256 = Self.sha256Hex(plaintext)
        try encryptAndSave(plaintext: plaintext, householdId: householdId, captureId: captureId)
        return ProcessedRoomPlanSummary(byteCount: plaintext.count, sha256: sha256)
    }

    /// Return only a local copy belonging to this exact evidence record.
    /// A missing file or hash mismatch must never display the wrong photo.
    public func reviewedImage(_ capture: CaptureProjection) throws -> Data? {
        guard [.jpeg, .heic].contains(capture.mediaType) else { return nil }
        return try reviewedCapture(capture)
    }

    public func reviewedCapture(_ capture: CaptureProjection) throws -> Data? {
        guard [.jpeg, .heic, .roomplanSummary].contains(capture.mediaType),
              (1...DocumentInbox.maxFileSizeBytes).contains(capture.byteCount) else { return nil }
        let url = fileURL(captureId: capture.id)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let length = BlobSizeLimit.maxCiphertextBytes(knownPlaintextByteCount: capture.byteCount)
        guard let stamp = try? SharedQueue.Stamp.regular(at: url), stamp.size == length else { return nil }
        let file = try SharedQueue.CheckedFile(url, cap: length)
        guard file.stamp == stamp else { return nil }
        guard let key = try keyStore.loadKey(householdId: capture.householdId) else { throw Error.householdKeyUnavailable }
        let bytes = try BlobCipher.open(ciphertext: file.contents(), key: key, kind: .capture,
                                        householdId: capture.householdId, recordId: capture.id)
        guard bytes.count == capture.byteCount, Self.sha256Hex(bytes) == capture.sha256,
              (try? SharedQueue.Stamp.regular(at: url)) == stamp else { return nil }
        return bytes
    }

    private static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Encrypts `plaintext` with the household's key (AES-GCM, `BlobCipher`) and writes the
    /// ciphertext locally. The AAD binds the ciphertext to exactly this household and capture.
    public func encryptAndSave(plaintext: Data, householdId: UUID, captureId: UUID) throws {
        guard let key = try keyStore.loadKey(householdId: householdId) else {
            throw Error.householdKeyUnavailable
        }
        let ciphertext = try BlobCipher.seal(plaintext: plaintext, key: key, kind: .capture, householdId: householdId, recordId: captureId)
        try write(ciphertext, captureId: captureId)
    }

    /// Writes ciphertext fetched from the cloud (`SyncTransport.downloadBlob`). No decryption is
    /// attempted here - that only happens at display time (`decryptedImageData`) - so this
    /// succeeds even on a device that does not have the household's key yet ("a device receives
    /// a blob before the key").
    public func saveDownloadedCiphertext(_ data: Data, captureId: UUID) throws {
        try write(data, captureId: captureId)
    }

    // Only the first arrival can fill an empty slot, even if a second
    // download and a verified repair were concurrently in flight.
    func acceptDownload(_ data: Data, captureId: UUID) throws {
        try ProtectedBlob(url: fileURL(captureId: captureId)).write(data, ifAbsent: true)
    }

    public func loadCiphertext(captureId: UUID) throws -> Data? {
        try ProtectedBlob(url: fileURL(captureId: captureId)).read()
    }

    /// Decrypts the locally-stored blob for display - the only time plaintext exists anywhere
    /// but transiently in memory ("Decrypt in memory only to display"). `nil` when there is no
    /// local file yet (the download is still pending); throws `.householdKeyUnavailable` when
    /// the file is present but the key has not arrived, and `BlobCipher.Error.decryptionFailed`
    /// for a wrong key, a wrong/tampered AAD, or corrupt ciphertext.
    public func decryptedImageData(householdId: UUID, captureId: UUID) throws -> Data? {
        guard let ciphertext = try loadCiphertext(captureId: captureId) else { return nil }
        guard let key = try keyStore.loadKey(householdId: householdId) else {
            throw Error.householdKeyUnavailable
        }
        return try BlobCipher.open(ciphertext: ciphertext, key: key, kind: .capture, householdId: householdId, recordId: captureId)
    }

    /// Removes the local file, if present. Idempotent on purpose: the same capture's deletion
    /// can be processed more than once (once locally, again when `capture.deleted` arrives back
    /// via sync on the same device, or on a device that already purged it).
    public func purgeLocalFile(captureId: UUID) throws {
        try ProtectedBlob(url: fileURL(captureId: captureId)).purge()
    }

    /// Fix round 2 (N3, security re-review): wipes every file this store has ever written to
    /// `directory`, not just the ones a specific list of capture ids names - used by
    /// `HouseholdStore.wipeLocalHouseholdCompletely`, where enumerating via projections
    /// (`allCaptures()`) would miss an orphan: a blob that arrived before its `capture.added`,
    /// one left behind by an ingest that failed right after saving, or one for a capture already
    /// tombstoned locally. Safe because a device only ever has one household's files in this
    /// directory at a time - `wipeLocalHouseholdCompletely`'s own precondition (never synced)
    /// guarantees nothing else could be relying on a file still being here.
    public func removeAllLocalFiles() throws {
        try ProtectedBlob.removeAll(in: directory)
    }

    /// Fix round 1 item L3 (security review): `.atomic` alongside `.completeFileProtection`,
    /// matching `DocumentBlobStore.write`'s own fix - never a half-written file another reader
    /// could observe.
    private func write(_ data: Data, captureId: UUID) throws {
        try ProtectedBlob(url: fileURL(captureId: captureId)).write(data)
    }
}

extension CaptureBlobStore {
    func custodyStatus(_ asset: CustodyFile) -> CustodyFileStatus {
        guard asset.kind != .document else { return .unreadable }
        return CustodyFileReader.check(asset, url: fileURL(captureId: asset.subject), keys: keyStore)
    }
}
