import CryptoKit
import Foundation
import Testing

@testable import HomerData

@Test func inMemoryStoreRoundTripsAKey() throws {
    let store = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    #expect(try store.loadKey(householdId: householdId) == nil)

    let key = SymmetricKey(size: .bits256)
    try store.store(key, householdId: householdId)
    let loaded = try store.loadKey(householdId: householdId)
    #expect(loaded.map { $0.withUnsafeBytes { Data($0) } } == key.withUnsafeBytes { Data($0) })
}

@Test func inMemoryStoreKeepsDifferentHouseholdsSeparate() throws {
    let store = InMemoryHouseholdKeyStore()
    let householdA = UUID()
    let householdB = UUID()
    try store.store(SymmetricKey(size: .bits256), householdId: householdA)
    #expect(try store.loadKey(householdId: householdB) == nil)
}

@Test func inMemoryStoreDeleteRemovesTheKey() throws {
    let store = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try store.store(SymmetricKey(size: .bits256), householdId: householdId)
    try store.delete(householdId: householdId)
    #expect(try store.loadKey(householdId: householdId) == nil)
}

/// Fix round 1 item 8, mirrored for the fake store: same contract as the Keychain-backed one.
@Test func inMemoryStoreStoringTheSameKeyAgainIsANoOp() throws {
    let store = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    let key = SymmetricKey(size: .bits256)
    try store.store(key, householdId: householdId)
    try store.store(key, householdId: householdId)
    #expect(try store.loadKey(householdId: householdId)?.withUnsafeBytes { Data($0) } == key.withUnsafeBytes { Data($0) })
}

@Test func inMemoryStoreThrowsAndKeepsBlockingOnAKeyMismatch() throws {
    let store = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try store.store(SymmetricKey(size: .bits256), householdId: householdId)

    #expect(throws: HouseholdKeyConflict(householdId: householdId)) {
        try store.store(SymmetricKey(size: .bits256), householdId: householdId)
    }
    #expect(throws: HouseholdKeyConflict(householdId: householdId)) {
        try store.loadKey(householdId: householdId)
    }

    try store.delete(householdId: householdId)
    #expect(try store.loadKey(householdId: householdId) == nil)
}

@Test func inMemoryStoreRejectsAKeyThatIsNot32Bytes() throws {
    let store = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    #expect(throws: HouseholdKeyWrongLength(byteCount: 16)) {
        try store.store(SymmetricKey(size: .bits128), householdId: householdId)
    }
}

/// `keyCreatingIfNeeded` (the default `HouseholdKeyStoring` extension) is what the brief means
/// by "on household creation, generate a 256-bit SymmetricKey": only the creating device ever
/// calls it, and calling it twice must not silently replace the key - every other device, and
/// every blob already encrypted under the first key, depends on it staying the same.
@Test func keyCreatingIfNeededGeneratesOnceThenReusesTheSameKey() throws {
    let store = InMemoryHouseholdKeyStore()
    let householdId = UUID()

    let first = try store.keyCreatingIfNeeded(householdId: householdId)
    let second = try store.keyCreatingIfNeeded(householdId: householdId)

    #expect(first.withUnsafeBytes { Data($0) } == second.withUnsafeBytes { Data($0) })
}

@Test func keyCreatingIfNeededProduces256Bits() throws {
    let store = InMemoryHouseholdKeyStore()
    let key = try store.keyCreatingIfNeeded(householdId: UUID())
    #expect(key.bitCount == 256)
}

// --- the real Keychain-backed store --------------------------------------------------------

/// Exercises `Security.framework` for real, the same way `CloudKitSyncTransport` is documented
/// as compiling and following the API correctly without a live iCloud account to prove it end
/// to end - this one *can* run here (the Keychain, unlike CloudKit, needs no account), so it
/// does. Always cleans up its own item so repeated test runs never collide.
@Test func keychainBackedStoreRoundTripsAKey() throws {
    let store = HouseholdKeyStore()
    let householdId = UUID()
    defer { try? store.delete(householdId: householdId) }

    #expect(try store.loadKey(householdId: householdId) == nil)

    let key = SymmetricKey(size: .bits256)
    try store.store(key, householdId: householdId)
    let loaded = try store.loadKey(householdId: householdId)
    #expect(loaded.map { $0.withUnsafeBytes { Data($0) } } == key.withUnsafeBytes { Data($0) })

    try store.delete(householdId: householdId)
    #expect(try store.loadKey(householdId: householdId) == nil)
}

/// Fix round 1 item 8: storing the identical key twice (the benign race - two syncs both landing
/// on "adopt the remote key" for a household this device already has it for) is a harmless
/// no-op, not an error.
@Test func keychainBackedStoreStoringTheSameKeyAgainIsANoOp() throws {
    let store = HouseholdKeyStore()
    let householdId = UUID()
    defer { try? store.delete(householdId: householdId) }

    let key = SymmetricKey(size: .bits256)
    try store.store(key, householdId: householdId)
    try store.store(key, householdId: householdId)  // must not throw

    let loaded = try store.loadKey(householdId: householdId)
    #expect(loaded.map { $0.withUnsafeBytes { Data($0) } } == key.withUnsafeBytes { Data($0) })
}

/// Fix round 1 item 8: a *different* key for a household that already has one is a real
/// conflict - never silently replaces it (no more "last store wins"), and blocks every
/// subsequent `loadKey` call too, not just the one `store` call that found the mismatch, so
/// capture and decryption stay blocked with a clear error until something resolves it.
@Test func keychainBackedStoreThrowsAndKeepsBlockingOnAKeyMismatch() throws {
    let store = HouseholdKeyStore()
    let householdId = UUID()
    defer { try? store.delete(householdId: householdId) }

    let first = SymmetricKey(size: .bits256)
    try store.store(first, householdId: householdId)
    let second = SymmetricKey(size: .bits256)

    #expect(throws: HouseholdKeyConflict(householdId: householdId)) {
        try store.store(second, householdId: householdId)
    }
    // The conflict keeps blocking `loadKey` too - not just the `store` call that found it -
    // which is what actually stops `CaptureBlobStore` from encrypting or decrypting with
    // whichever key happened to win.
    #expect(throws: HouseholdKeyConflict(householdId: householdId)) {
        try store.loadKey(householdId: householdId)
    }

    // `delete` clears the conflict along with the key, so a resolved household can start clean.
    try store.delete(householdId: householdId)
    #expect(try store.loadKey(householdId: householdId) == nil)
}

/// Fix round 1 item 8: a key that isn't exactly 256 bits is rejected outright, whether it is
/// freshly generated (never happens in practice) or - the real risk - corrupt/malformed data
/// that arrived over sync.
@Test func keychainBackedStoreRejectsAKeyThatIsNot32Bytes() throws {
    let store = HouseholdKeyStore()
    let householdId = UUID()
    defer { try? store.delete(householdId: householdId) }

    let tooShort = SymmetricKey(size: .bits128)
    #expect(throws: HouseholdKeyWrongLength(byteCount: 16)) {
        try store.store(tooShort, householdId: householdId)
    }
    #expect(try store.loadKey(householdId: householdId) == nil)  // rejected, not stored
}
