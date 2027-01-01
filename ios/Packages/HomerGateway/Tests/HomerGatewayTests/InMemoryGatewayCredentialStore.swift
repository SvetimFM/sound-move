import Foundation
@testable import HomerGateway

/// An in-memory fake for `GatewayCredentialStoring` (SECURITY_BAR 2: no real Keychain in tests) -
/// mirrors `HomerData`'s own `InMemoryHouseholdKeyStore` pattern.
final class InMemoryGatewayCredentialStore: GatewayCredentialStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var credential: GatewayCredential?
    private var _storeCallCount = 0
    private var _deleteCallCount = 0

    init(initial: GatewayCredential? = nil) {
        credential = initial
    }

    var storeCallCount: Int { lock.withLock { _storeCallCount } }
    var deleteCallCount: Int { lock.withLock { _deleteCallCount } }

    func load() throws -> GatewayCredential? {
        lock.withLock { credential }
    }

    func store(_ credential: GatewayCredential) throws {
        lock.withLock {
            self.credential = credential
            _storeCallCount += 1
        }
    }

    func delete() throws {
        lock.withLock {
            credential = nil
            _deleteCallCount += 1
        }
    }
}
