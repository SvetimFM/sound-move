import CryptoKit
import Foundation
import Security

/// Stores and retrieves a household's blob-encryption key. `HouseholdKeyStore` (Keychain,
/// `Security.framework`) is the real implementation; `InMemoryHouseholdKeyStore` is a fake for
/// tests that simulates a device with no Keychain of its own to inspect.
///
/// Implementations must never let the key material appear in a thrown error's description or
/// any log (docs/briefs/phase-1c-capture-and-encrypted-blobs.md "Keep key material out of logs,
/// errors and test output") - `KeychainError` below carries only an `OSStatus` or a fixed
/// string, never key bytes.
///
/// Fix round 1 item 8: `store` never silently overwrites. Storing the *same* key again (bytes
/// equal) is a harmless no-op; storing a *different* one for a household that already has a key
/// throws `HouseholdKeyConflict` instead of replacing it - a real conflict (two devices each
/// insisting on a different key) must block capture and decryption with a clear error, never
/// resolve itself by picking one silently. Once a household is flagged conflicted, `loadKey`
/// keeps throwing that same error too, so every key-dependent operation (`CaptureBlobStore`
/// encrypting or decrypting, `HouseholdSyncer` re-uploading) is blocked the same way, until
/// whatever resolves the conflict calls `delete` and stores afresh.
public protocol HouseholdKeyStoring: Sendable {
    func loadKey(householdId: UUID) throws -> SymmetricKey?
    func store(_ key: SymmetricKey, householdId: UUID) throws
    func delete(householdId: UUID) throws
}

/// A different key was offered for a household that already has one - never silently resolved
/// (Fix round 1 item 8). Carries no key material, per this file's own rule.
public struct HouseholdKeyConflict: Error, Equatable, Sendable {
    public let householdId: UUID
    public init(householdId: UUID) { self.householdId = householdId }
}

/// A key that isn't exactly 256 bits (32 bytes) was offered - either a local programming error
/// (`SymmetricKey(size: .bits256)` always satisfies this) or, for data arriving over sync,
/// corrupt or malformed remote data. Never adopted either way (Fix round 1 item 8).
public struct HouseholdKeyWrongLength: Error, Equatable, Sendable {
    public let byteCount: Int
    public init(byteCount: Int) { self.byteCount = byteCount }
}

extension HouseholdKeyStoring {
    /// Returns the existing key for `householdId`, or generates, stores and returns a fresh
    /// 256-bit one (docs/briefs/phase-1c-capture-and-encrypted-blobs.md "On household creation,
    /// generate a 256-bit SymmetricKey with CryptoKit"). Callers must only call this on the
    /// device that is *creating* the household - every other device must instead receive the
    /// key via sync (`SyncTransport.downloadHouseholdKey`), never invent its own, or different
    /// devices would end up with different keys for the same household.
    public func keyCreatingIfNeeded(householdId: UUID) throws -> SymmetricKey {
        if let existing = try loadKey(householdId: householdId) { return existing }
        let key = SymmetricKey(size: .bits256)
        try store(key, householdId: householdId)
        return key
    }
}

/// Keychain-backed storage for one household's symmetric blob key: this-device-only,
/// available after first unlock (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) -
/// readable while the device is locked is never needed (capture and display both require an
/// unlocked, foregrounded app), and "this device only" is deliberate: the key is independently
/// synced as a `HouseholdKey` CloudKit record instead of riding along in the iCloud Keychain,
/// so it still propagates to other devices even though this Keychain item itself does not
/// (docs/briefs/phase-1c-capture-and-encrypted-blobs.md).
///
/// Uses `Security.framework` directly (`SecItemAdd`/`SecItemCopyMatching`/`SecItemDelete`) - no
/// hand-rolled crypto, and no third-party Keychain wrapper.
public struct HouseholdKeyStore: HouseholdKeyStoring {
    private static let service = "fm.svetim.homer.household-key"
    /// A separate, valueless marker item (Fix round 1 item 8): once set for a household,
    /// `loadKey` blocks on it before ever reading the real key, so a conflict stays blocking
    /// across every subsequent call, not just the one `store` call that first detected it.
    private static let conflictService = "fm.svetim.homer.household-key-conflict"

    public init() {}

    public func loadKey(householdId: UUID) throws -> SymmetricKey? {
        guard try !hasConflictMarker(householdId: householdId) else {
            throw HouseholdKeyConflict(householdId: householdId)
        }

        var query = Self.query(service: Self.service, householdId: householdId)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data else { throw KeychainError.unexpectedData }
            return SymmetricKey(data: data)
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.osStatus(status)
        }
    }

    /// Fix round 1 item 8: no `delete`-then-`add` - `SecItemAdd` on an id that already has an
    /// item fails with `errSecDuplicateItem` on its own, which is exactly the "no silent
    /// overwrite" behavior a mismatch must have. Storing the identical key again is still a
    /// harmless no-op; storing a genuinely different one sets the conflict marker (so every
    /// later `loadKey` call blocks too, not just this one) and throws.
    public func store(_ key: SymmetricKey, householdId: UUID) throws {
        guard key.bitCount == 256 else { throw HouseholdKeyWrongLength(byteCount: key.bitCount / 8) }
        guard try !hasConflictMarker(householdId: householdId) else {
            throw HouseholdKeyConflict(householdId: householdId)
        }

        var attributes = Self.query(service: Self.service, householdId: householdId)
        attributes[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status == errSecSuccess { return }
        guard status == errSecDuplicateItem else { throw KeychainError.osStatus(status) }

        let existing = try loadKeyIgnoringConflictMarker(householdId: householdId)
        guard existing?.withUnsafeBytes({ Data($0) }) == key.withUnsafeBytes({ Data($0) }) else {
            try setConflictMarker(householdId: householdId)
            throw HouseholdKeyConflict(householdId: householdId)
        }
    }

    public func delete(householdId: UUID) throws {
        let status = SecItemDelete(Self.query(service: Self.service, householdId: householdId) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.osStatus(status)
        }
        let conflictStatus = SecItemDelete(Self.query(service: Self.conflictService, householdId: householdId) as CFDictionary)
        guard conflictStatus == errSecSuccess || conflictStatus == errSecItemNotFound else {
            throw KeychainError.osStatus(conflictStatus)
        }
    }

    private func loadKeyIgnoringConflictMarker(householdId: UUID) throws -> SymmetricKey? {
        var query = Self.query(service: Self.service, householdId: householdId)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data else { throw KeychainError.unexpectedData }
            return SymmetricKey(data: data)
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.osStatus(status)
        }
    }

    private func hasConflictMarker(householdId: UUID) throws -> Bool {
        var query = Self.query(service: Self.conflictService, householdId: householdId)
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        switch status {
        case errSecSuccess: return true
        case errSecItemNotFound: return false
        default: throw KeychainError.osStatus(status)
        }
    }

    private func setConflictMarker(householdId: UUID) throws {
        var attributes = Self.query(service: Self.conflictService, householdId: householdId)
        attributes[kSecValueData as String] = Data([1])
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess || status == errSecDuplicateItem else {
            throw KeychainError.osStatus(status)
        }
    }

    private static func query(service: String, householdId: UUID) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: householdId.uuidString,
        ]
    }
}

/// Never includes key material: just the `OSStatus` Security.framework returned, or a fixed
/// string for a result shaped differently than expected.
public enum KeychainError: Error, Equatable, Sendable {
    case osStatus(OSStatus)
    case unexpectedData
}

/// An in-memory fake, for tests that want a deterministic, inspectable key store without
/// touching the real Keychain - in particular, two independent instances simulate two devices
/// that each start out with no knowledge of the other's keys, which is exactly what the "a
/// device receives a blob before the key" scenario needs
/// (docs/briefs/phase-1c-capture-and-encrypted-blobs.md).
public final class InMemoryHouseholdKeyStore: HouseholdKeyStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var keysByHousehold: [UUID: SymmetricKey] = [:]
    /// Mirrors the real store's conflict marker (Fix round 1 item 8): once set, `loadKey` keeps
    /// throwing for this household until `delete` clears it.
    private var conflictedHouseholds: Set<UUID> = []

    public init() {}

    public func loadKey(householdId: UUID) throws -> SymmetricKey? {
        try lock.withLock {
            guard !conflictedHouseholds.contains(householdId) else { throw HouseholdKeyConflict(householdId: householdId) }
            return keysByHousehold[householdId]
        }
    }

    /// Fix round 1 item 8: no silent overwrite. The same key again is a no-op; a different one
    /// for a household that already has one flags the conflict (so every later `loadKey` call
    /// blocks too) and throws, rather than replacing it.
    public func store(_ key: SymmetricKey, householdId: UUID) throws {
        guard key.bitCount == 256 else { throw HouseholdKeyWrongLength(byteCount: key.bitCount / 8) }
        try lock.withLock {
            guard !conflictedHouseholds.contains(householdId) else { throw HouseholdKeyConflict(householdId: householdId) }
            if let existing = keysByHousehold[householdId] {
                guard existing.withUnsafeBytes({ Data($0) }) == key.withUnsafeBytes({ Data($0) }) else {
                    conflictedHouseholds.insert(householdId)
                    throw HouseholdKeyConflict(householdId: householdId)
                }
                return
            }
            keysByHousehold[householdId] = key
        }
    }

    public func delete(householdId: UUID) throws {
        lock.withLock {
            keysByHousehold.removeValue(forKey: householdId)
            conflictedHouseholds.remove(householdId)
        }
    }
}
