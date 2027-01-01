import CryptoKit
import Darwin
import Foundation

/// These two directories belong to the app. Serialize their writers, including
/// the ordinary sync path. Never hold this lock across an await, database query
/// or Keychain call. A reader can detect an atomic replacement from its stamp.
struct ProtectedBlob: Sendable {
    private static let lock = NSLock()
    let url: URL
    // Retain the legacy name. Never rotate away a potentially unique copy.
    var saved: [URL] {
        ["quarantined", "quarantined-2", "quarantined-3"].map { url.appendingPathExtension($0) }
    }

    enum Position: Equatable, Sendable {
        case absent
        case active(SharedQueue.Stamp)
        case inaccessible

        init(_ url: URL) {
            var info = stat()
            if lstat(url.path, &info) != 0 {
                self = errno == ENOENT ? .absent : .inaccessible
            } else if let stamp = try? SharedQueue.Stamp(info) {
                self = .active(stamp)
            } else {
                self = .inaccessible
            }
        }
    }

    var position: Position { Position(url) }
    var hasSavedCopy: Bool { saved.contains { if case .active = Position($0) { true } else { false } } }

    func read() throws -> Data? {
        if position == .absent { return nil }
        let source = try SharedQueue.CheckedFile(
            url, cap: BlobSizeLimit.maxCiphertextBytes(knownPlaintextByteCount: nil))
        let bytes = try source.contents()
        guard position == .active(source.stamp) else { throw FileRecoveryError.changed }
        return bytes
    }

    func write(_ data: Data, ifAbsent: Bool = false) throws {
        try Self.lock.withLock {
            if ifAbsent {
                switch position {
                case .absent: break
                case .active: return
                case .inaccessible: throw FileRecoveryError.storage
                }
            }
            try data.write(to: url, options: [.atomic, .completeFileProtection])
        }
    }

    private func keepLocked(_ baseline: Position) throws -> URL? {
        guard position == baseline else { throw FileRecoveryError.changed }
        if baseline == .absent { return nil }
        guard case .active = baseline else { throw FileRecoveryError.storage }
        guard let spare = saved.first(where: { Position($0) == .absent }) else { throw FileRecoveryError.noSpace }
        try FileManager.default.moveItem(at: url, to: spare)
        return spare
    }

    func quarantine(_ baseline: Position) throws {
        _ = try Self.lock.withLock { try keepLocked(baseline) }
    }

    /// Only after authentication, exact-size and digest checks. Keep the
    /// prior encrypted bytes even after a successful repair. A failed write
    /// attempts to put them back at the old path.
    func install(_ ciphertext: Data, replacing baseline: Position) throws {
        try Self.lock.withLock {
            try Task.checkCancellation()
            let prior = try keepLocked(baseline)
            do {
                try ciphertext.write(to: url, options: [.atomic, .completeFileProtection])
            } catch {
                if let prior, position == .absent { try? FileManager.default.moveItem(at: prior, to: url) }
                throw FileRecoveryError.storage
            }
        }
    }

    /// Do not touch a replacement file or a quarantined copy. A reservation
    /// is evidence only of the exact ciphertext prepared for a new photo or PDF.
    func removePreparation(digest: Data) throws {
        try Self.lock.withLock {
            guard let bytes = try read(), Data(SHA256.hash(data: bytes)) == digest else { return }
            if unlink(url.path) != 0 && errno != ENOENT { throw FileRecoveryError.storage }
        }
    }

    func purge() throws {
        try Self.lock.withLock {
            var failed = false
            for file in [url] + saved {
                if unlink(file.path) != 0 && errno != ENOENT { failed = true }
            }
            if failed { throw FileRecoveryError.storage }
        }
    }

    static func removeAll(in directory: URL) throws {
        try lock.withLock {
            let manager = FileManager.default
            guard try manager.attributesOfItem(atPath: directory.path)[.type] as? FileAttributeType == .typeDirectory
            else { throw HouseholdStorage.Failure.unreadableDirectory }
            for item in try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
                try manager.removeItem(at: item)
            }
        }
    }
}
