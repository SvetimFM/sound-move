import CryptoKit
import Foundation
import Testing

@testable import HomerDomain

@Test func sameCommandIdAndIndexAlwaysDeriveTheSameId() {
    let commandId = UUID()
    let a = DeterministicID.derive(from: commandId, index: 0)
    let b = DeterministicID.derive(from: commandId, index: 0)
    #expect(a == b)
}

@Test func differentIndicesDeriveDifferentIds() {
    let commandId = UUID()
    let event0 = DeterministicID.derive(from: commandId, index: 0)
    let event1 = DeterministicID.derive(from: commandId, index: 1)
    #expect(event0 != event1)
}

@Test func differentCommandIdsDeriveDifferentIds() {
    let a = DeterministicID.derive(from: UUID(), index: 0)
    let b = DeterministicID.derive(from: UUID(), index: 0)
    #expect(a != b)
}

@Test func derivedIdIsAWellFormedVersion4Uuid() {
    let id = DeterministicID.derive(from: UUID(), index: 0)
    // UUID's own `uuidString` always renders in canonical 8-4-4-4-12 form; what's worth
    // checking is that the version and variant nibbles this derivation sets are visible there.
    let parts = id.uuidString.split(separator: "-")
    #expect(parts.count == 5)
    #expect(parts[2].first == "4")
    #expect(["8", "9", "a", "b"].contains(parts[3].first.map { String($0).lowercased() }))
}

// MARK: - Fix round 1 item 5: documentId/command ids deterministic from the plaintext SHA-256

private let fixedHouseholdId = UUID()

@Test func deriveFromSHA256IsStableForTheSameHashAndSalt() {
    let sha256 = String(repeating: "a", count: 64)
    let a = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: fixedHouseholdId, householdKey: nil)
    let b = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: fixedHouseholdId, householdKey: nil)
    #expect(a == b)
}

@Test func deriveFromSHA256DiffersByHash() {
    let a = DeterministicID.deriveFromSHA256(
        String(repeating: "a", count: 64), salt: "document.received", householdId: fixedHouseholdId, householdKey: nil,
    )
    let b = DeterministicID.deriveFromSHA256(
        String(repeating: "b", count: 64), salt: "document.received", householdId: fixedHouseholdId, householdKey: nil,
    )
    #expect(a != b)
}

@Test func deriveFromSHA256DiffersBySaltEvenForTheSameHash() {
    let sha256 = String(repeating: "a", count: 64)
    let received = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: fixedHouseholdId, householdKey: nil)
    let moveAssigned = DeterministicID.deriveFromSHA256(
        sha256, salt: "document.move_assigned", householdId: fixedHouseholdId, householdKey: nil,
    )
    #expect(received != moveAssigned)
}

// MARK: - Fix round 2 item 7: document ids not linkable across households

/// The literal ask: "same PDF in two households -> different ids" - both without a household key
/// (the documented fallback) and with one.
@Test func deriveFromSHA256DiffersByHouseholdIdEvenForTheSameHashAndSaltWithNoKey() {
    let sha256 = String(repeating: "a", count: 64)
    let householdA = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: UUID(), householdKey: nil)
    let householdB = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: UUID(), householdKey: nil)
    #expect(householdA != householdB)
}

@Test func deriveFromSHA256DiffersByHouseholdIdEvenForTheSameHashSaltAndKey() {
    let sha256 = String(repeating: "a", count: 64)
    let sharedKey = SymmetricKey(size: .bits256)
    let householdA = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: UUID(), householdKey: sharedKey)
    let householdB = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: UUID(), householdKey: sharedKey)
    #expect(householdA != householdB)
}

/// The unlinkability guarantee a plain householdId-salted hash alone would not give: two
/// households, each with its own (different) key, derive different ids for the same document
/// even though an outside observer who only sees the two resulting ids (never the keys) cannot
/// replicate either computation at all. Tests the actual HMAC path is taken (not silently falling
/// back to the keyless branch) by checking it disagrees with what the keyless derivation would
/// have produced for the same inputs.
@Test func deriveFromSHA256WithAKeyDisagreesWithTheKeylessFallbackForTheSameInputs() {
    let sha256 = String(repeating: "a", count: 64)
    let householdId = UUID()
    let withoutKey = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: nil)
    let withKey = DeterministicID.deriveFromSHA256(
        sha256, salt: "document.received", householdId: householdId, householdKey: SymmetricKey(size: .bits256),
    )
    #expect(withoutKey != withKey)
}

@Test func deriveFromSHA256WithAKeyIsStableForTheSameInputs() {
    let sha256 = String(repeating: "a", count: 64)
    let householdId = UUID()
    let key = SymmetricKey(size: .bits256)
    let a = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: key)
    let b = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: key)
    #expect(a == b)
}

/// Two households that happen to end up with different keys (the overwhelmingly likely case -
/// each is independently a random 256-bit value) derive different ids for the exact same document
/// even when - adversarially - they share the same householdId-salted keyless fallback would have
/// produced; this is the property that actually matters (the key, not just the id, drives it).
@Test func deriveFromSHA256WithDifferentKeysDiffersForTheSameHashSaltAndHouseholdId() {
    let sha256 = String(repeating: "a", count: 64)
    let householdId = UUID()
    let a = DeterministicID.deriveFromSHA256(
        sha256, salt: "document.received", householdId: householdId, householdKey: SymmetricKey(size: .bits256),
    )
    let b = DeterministicID.deriveFromSHA256(
        sha256, salt: "document.received", householdId: householdId, householdKey: SymmetricKey(size: .bits256),
    )
    #expect(a != b)
}

// MARK: - Issue #26: the id HMAC key is separated (HKDF) from the household's AES-GCM blob key

/// Known-answer test: a fixed test key, sha256, salt and householdId, with the expected UUID
/// computed independently (Python's `hashlib`/`hmac`, not CryptoKit) per RFC 5869 - HKDF-SHA256
/// over the test key with `info = "homer.id.v1"`, no salt (so the all-zero, HashLen-length salt
/// RFC 5869 specifies), truncated to 32 bytes, used as the `HMAC<SHA256>` key over
/// `sha256 || salt || householdId.uuidString`. Pins the exact derivation this fix round
/// introduces, independent of the production code's own `idKey(from:)` (which is private and so
/// isn't called directly here) - if `deriveFromSHA256` ever stopped using HKDF, or changed the
/// label, output length or HMAC input order, this would fail.
@Test func deriveFromSHA256MatchesAKnownAnswerForAFixedTestKey() {
    let testKey = SymmetricKey(data: Data(repeating: 0x01, count: 32))
    let sha256 = String(repeating: "c", count: 64)
    // Hex letters in the household id pin that the HMAC input is `uuidString`'s upper-case form:
    // a port that lower-cases it would produce 224bb855-4304-41bf-99f4-9e33b3eefa61 instead.
    // Expected value computed independently with RFC 5869 HKDF-SHA256 and HMAC-SHA256 in Python.
    let householdId = UUID(uuidString: "A1B2C3D4-E5F6-4789-ABCD-EF0123456789")!

    let id = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: testKey)

    #expect(id.uuidString.lowercased() == "7951ddaa-8ab9-47b0-a0d2-2974516d67fc")
}

/// The id key differs from the blob key (SECURITY_BAR item 5, "one key never serves two
/// purposes"): using the household key *directly* as the HMAC key (the pre-fix behavior) must
/// disagree with what `deriveFromSHA256` now produces for the exact same inputs - otherwise the
/// HKDF step would be a no-op and the blob key would still effectively be the id key.
@Test func deriveFromSHA256DiffersFromHMACingTheHouseholdKeyDirectly() {
    let householdKey = SymmetricKey(data: Data(repeating: 0x01, count: 32))
    let sha256 = String(repeating: "c", count: 64)
    let salt = "document.received"
    let householdId = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!

    let actual = DeterministicID.deriveFromSHA256(sha256, salt: salt, householdId: householdId, householdKey: householdKey)

    var directHMAC = HMAC<SHA256>(key: householdKey)
    directHMAC.update(data: Data(sha256.utf8))
    directHMAC.update(data: Data(salt.utf8))
    directHMAC.update(data: Data(householdId.uuidString.utf8))
    let digest = Array(directHMAC.finalize())
    var bytes = Array(digest.prefix(16))
    bytes[6] = (bytes[6] & 0x0F) | 0x40
    bytes[8] = (bytes[8] & 0x3F) | 0x80
    let tuple: uuid_t = (
        bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
        bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
    )
    let directBlobKeyId = UUID(uuid: tuple)

    #expect(actual != directBlobKeyId)
    // And the known-answer test above pins exactly what `actual` should be, so this isn't just
    // "differs from the old value" - it differs *and* matches the independently-computed HKDF path.
    #expect(actual.uuidString.lowercased() == "fed322f9-47fa-400c-b6d2-7683b1e17efe")
    #expect(directBlobKeyId.uuidString.lowercased() == "a5d8564d-110e-442a-aed1-fefe74831cec")
}
