import Foundation
@testable import HomerGateway

/// A scripted fake for `AppAttestProviding` (SECURITY_BAR 2: "No real Keychain, iCloud or App
/// Attest in tests") - `GatewayAuthenticatorTests` and `GatewayClientTests` drive every
/// attestation/assertion outcome through this, never the real `DCAppAttestService`.
final class FakeAppAttestProvider: AppAttestProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var supported = true
    var generateKeyResult: Result<String, Error> = .success("fake-key-id")
    var attestKeyResult: Result<Data, Error> = .success(Data("fake-attestation".utf8))
    var generateAssertionResult: Result<Data, Error> = .success(Data("fake-assertion".utf8))

    private var _generateKeyCallCount = 0
    private var _attestKeyCallCount = 0
    private var _generateAssertionCallCount = 0

    var isSupported: Bool {
        lock.withLock { supported }
    }

    func setSupported(_ value: Bool) {
        lock.withLock { supported = value }
    }

    var generateKeyCallCount: Int { lock.withLock { _generateKeyCallCount } }
    var attestKeyCallCount: Int { lock.withLock { _attestKeyCallCount } }
    var generateAssertionCallCount: Int { lock.withLock { _generateAssertionCallCount } }

    func generateKey() async throws -> String {
        lock.withLock { _generateKeyCallCount += 1 }
        return try generateKeyResult.get()
    }

    func attestKey(_ keyId: String, clientDataHash: Data) async throws -> Data {
        lock.withLock { _attestKeyCallCount += 1 }
        return try attestKeyResult.get()
    }

    func generateAssertion(_ keyId: String, clientDataHash: Data) async throws -> Data {
        lock.withLock { _generateAssertionCallCount += 1 }
        return try generateAssertionResult.get()
    }
}

