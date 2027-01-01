import Foundation
import Security

/// One App Attest credential this device has attested (ADR-0008): the attested key's id and the
/// gateway's most recently issued refresh credential for it. There is at most one per device -
/// App Attest is attested once per *install*, not per household, so this is keyed by nothing at
/// all (a single Keychain item, not one per household like `HomerData`'s `HouseholdKeyStore`).
public struct GatewayCredential: Codable, Equatable, Sendable {
    public let keyId: String
    public let refreshCredential: String

    public init(keyId: String, refreshCredential: String) {
        self.keyId = keyId
        self.refreshCredential = refreshCredential
    }
}

/// `GatewayKeychainCredentialStore` (Keychain, `Security.framework`) is the real implementation;
/// tests use an in-memory fake (`HomerGatewayTests/InMemoryGatewayCredentialStore.swift` -
/// SECURITY_BAR 2: no real Keychain in tests).
///
/// Implementations must never let `refreshCredential` or `keyId` appear in a thrown error's
/// description or any log (mirrors `HouseholdKeyStore`'s own rule for key material) -
/// `GatewayCredentialStoreError` carries only an `OSStatus` or a fixed string, never credential
/// content.
public protocol GatewayCredentialStoring: Sendable {
    func load() throws -> GatewayCredential?
    func store(_ credential: GatewayCredential) throws
    /// TestFlight brief, "Reset": deleting all data must delete this too, so the next call
    /// attests a fresh key.
    func delete() throws
}

/// Never includes credential content: just the `OSStatus` Security.framework returned, or a
/// fixed string for a result shaped differently than expected.
public enum GatewayCredentialStoreError: Error, Equatable, Sendable {
    case osStatus(OSStatus)
    case unexpectedData
}

/// Keychain-backed storage: a generic password, `AfterFirstUnlockThisDeviceOnly` (ADR-0008
/// deliverable: "The Keychain store uses a generic password, AfterFirstUnlockThisDeviceOnly,
/// never synchronizable"). Never adds `kSecAttrSynchronizable` - by omission, exactly like
/// `HouseholdKeyStore`, a Keychain item is never synchronized to iCloud Keychain.
///
/// Unlike `HouseholdKeyStore`, storing a new credential always replaces whatever was there
/// (delete, then add): a refreshed credential is *supposed* to replace the previous one every
/// time - there is no legitimate "two different values offered for the same install" conflict to
/// detect here, unlike a household's blob-encryption key.
///
/// Uses `Security.framework` directly (`SecItemAdd`/`SecItemCopyMatching`/`SecItemDelete`) - no
/// hand-rolled crypto, and no third-party Keychain wrapper.
public struct GatewayKeychainCredentialStore: GatewayCredentialStoring {
    private static let service = "fm.svetim.homer.gateway-credential"
    private static let account = "default"

    public init() {}

    public func load() throws -> GatewayCredential? {
        var query = Self.query()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data else { throw GatewayCredentialStoreError.unexpectedData }
            do {
                return try JSONDecoder().decode(GatewayCredential.self, from: data)
            } catch {
                throw GatewayCredentialStoreError.unexpectedData
            }
        case errSecItemNotFound:
            return nil
        default:
            throw GatewayCredentialStoreError.osStatus(status)
        }
    }

    public func store(_ credential: GatewayCredential) throws {
        try delete()
        var attributes = Self.query()
        attributes[kSecValueData as String] = try JSONEncoder().encode(credential)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw GatewayCredentialStoreError.osStatus(status) }
    }

    public func delete() throws {
        let status = SecItemDelete(Self.query() as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw GatewayCredentialStoreError.osStatus(status)
        }
    }

    private static func query() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
