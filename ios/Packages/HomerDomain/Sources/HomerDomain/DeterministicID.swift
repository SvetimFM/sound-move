import CryptoKit
import Foundation

/// Derives stable UUIDs from a command id plus a small integer index, so retrying the exact same
/// command (same `commandId`) always produces the exact same ids - the key to `append()`'s
/// insert-ignoring-duplicates being a true idempotent retry (ios/Packages/HomerData), and to a
/// command's own id derivations being reproducible in tests.
///
/// By convention, each command's slot 0 is any *new* entity id it introduces (a homeId, moveId or
/// householdId - the "created" event's id and the entity's own id are allowed to differ, so this
/// keeps them independently derivable), and the remaining slots are its event ids in order.
///
/// Not encryption and not used as one (schemas/README.md's "no custom cryptography" note is about
/// encrypting blob content, which this phase doesn't do at all): SHA-256 is just a convenient,
/// well-distributed way to turn (commandId, index) into 128 pseudo-random bits, shaped into a
/// UUID. Swift's `Hasher` was not an option here because it's randomly seeded per process and so
/// is not reproducible across devices or runs.
public enum DeterministicID {
    public static func derive(from commandId: UUID, index: Int) -> UUID {
        var hasher = SHA256()
        withUnsafeBytes(of: commandId.uuid) { hasher.update(bufferPointer: $0) }
        var indexBytes = Int64(index).bigEndian
        withUnsafeBytes(of: &indexBytes) { hasher.update(bufferPointer: $0) }
        return uuid(fromHashOutput: hasher.finalize())
    }

    /// Derives a document's id, and the command id of the `document.received` command that
    /// introduces it, directly from its plaintext SHA-256 (fix round 1 item 5, "idempotent
    /// import" - "documentId and command ids are deterministic from the plaintext SHA-256 (a
    /// UUIDv5-style derivation)"). The *same file*, hashed to the same sha256, always derives
    /// the same id - whether this is the first import attempt or the fifth retry after a crash -
    /// so `HouseholdStore.append`'s existing "an id it has already seen is a no-op" behavior is
    /// what actually makes a retried import produce no duplicate: the retry's `document.received`
    /// envelope is bit-for-bit the same envelope, not merely an event with the same payload.
    ///
    /// `salt` distinguishes different *commands* derived from the same document's hash (the
    /// `document.received` command itself, vs. a later `document.move_assigned` command for the
    /// same document) from one another - without it, two different commands for the same
    /// document would collide on the same id. Each caller uses a fixed, distinct salt.
    ///
    /// Fix round 2 item 7 ("document ids not linkable across households"): a plain, keyless hash
    /// of `(sha256, salt)` alone would derive the *exact same* documentId for the exact same PDF
    /// shared into two different households - e.g. the same mover's quote template emailed to two
    /// households, or two roommates each sharing their copy of the same lease. An id is not
    /// secret, but it is visible to anything that can see both households' event logs (sync
    /// transport, a CloudKit zone listing, or - since fix round 2 - the plaintext `doc-<documentId>`
    /// CloudKit record name) - a matching id across two households would let an outside observer
    /// confirm the two households received byte-identical content, without ever seeing the content
    /// itself. `householdKey` (when available - every household has one before any document import
    /// can happen in practice) makes this infeasible to test from the outside: HMAC-SHA256 keyed by
    /// a secret only this household's own devices hold, so computing the expected id for a
    /// candidate document requires already knowing that secret. `householdId` is folded into both
    /// branches regardless (cheap, and a defense-in-depth second dimension - see below), so a
    /// document's id always varies by household even before considering the key.
    ///
    /// Issue #26 (security review, key separation - SECURITY_BAR item 5): `householdKey` is the
    /// household's AES-GCM *blob* key (`HouseholdKeyStore`/`BlobCipher`), not an id key. Using it
    /// directly as the HMAC key would make that one key serve two purposes - a document's
    /// content-derived id and the blob's encryption key would both be recoverable from the same
    /// secret. `idKey(from:)` below derives a separate key via HKDF-SHA256 (CryptoKit's
    /// `HKDF<SHA256>`, no hand-rolled primitives) under its own label (`homer.id.v1`, matching the
    /// gateway's "one label per purpose" convention - `services/gateway/src/auth/tokens.ts`) before
    /// it ever reaches `HMAC<SHA256>`, so the blob key itself is never used as a MAC key and
    /// compromising one purpose's derived key never exposes the household key or the other
    /// purpose's key.
    ///
    /// `householdKey` `nil` is the documented fallback for when the key genuinely isn't available
    /// yet (a brand-new household whose key hasn't finished generating, or one still waiting for
    /// its key to sync from another device) - folds `householdId` in with a plain, unkeyed
    /// SHA-256 instead. This still guarantees "different ids" (the actual, literal ask): two
    /// households never collide, because every household has a distinct id. What it does *not*
    /// give up only in the fallback case is the *unlinkability* guarantee above - `householdId` is
    /// not secret (it names the CloudKit zone), so an outside party who already has a specific
    /// candidate document and this household's id could still test that one guess. This fallback
    /// is expected to be rare and self-healing: the very next successful call (once the key
    /// exists) takes the HMAC branch instead, and nothing ever migrates an id computed under the
    /// fallback - whichever branch a given import actually used is permanently what
    /// `document.received` committed for it.
    public static func deriveFromSHA256(_ sha256: String, salt: String, householdId: UUID, householdKey: SymmetricKey?) -> UUID {
        if let householdKey {
            var hmac = HMAC<SHA256>(key: idKey(from: householdKey))
            hmac.update(data: Data(sha256.utf8))
            hmac.update(data: Data(salt.utf8))
            hmac.update(data: Data(householdId.uuidString.utf8))
            return uuid(fromHashOutput: hmac.finalize())
        }
        var hasher = SHA256()
        hasher.update(data: Data(sha256.utf8))
        hasher.update(data: Data(salt.utf8))
        hasher.update(data: Data(householdId.uuidString.utf8))
        return uuid(fromHashOutput: hasher.finalize())
    }

    /// Issue #26: a household-scoped, purpose-separated key for content-derived id HMACs, derived
    /// from the household's AES-GCM blob key via HKDF-SHA256 under a distinct `info` label
    /// (`homer.id.v1`) - never the blob key itself. No salt (matching `services/gateway`'s own
    /// HKDF derivations): `householdKey` is already a full-entropy 256-bit `CryptoKit`-generated
    /// key, so an HKDF salt adds nothing a label doesn't already give. CryptoKit's `HKDF<SHA256>`
    /// only - no hand-rolled primitives (SECURITY_BAR item 5).
    private static func idKey(from householdKey: SymmetricKey) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: householdKey, info: Data(idKeyInfoLabel.utf8), outputByteCount: 32)
    }

    private static let idKeyInfoLabel = "homer.id.v1"

    private static func uuid(fromHashOutput digest: some Sequence<UInt8>) -> UUID {
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x40  // version 4
        bytes[8] = (bytes[8] & 0x3F) | 0x80  // variant (RFC 4122)
        let tuple: uuid_t = (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        )
        return UUID(uuid: tuple)
    }
}
