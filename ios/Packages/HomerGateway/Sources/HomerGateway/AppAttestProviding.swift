import DeviceCheck
import Foundation

/// Wraps `DCAppAttestService` (ADR-0008) behind a protocol so `GatewayAuthenticator` is testable
/// with no Secure Enclave, no entitlement and no real device (SECURITY_BAR 2: "No real...
/// DCAppAttestService... in tests"). `RealAppAttestProvider` is the only production
/// implementation and does nothing but forward to `DCAppAttestService.shared`; every decision
/// about *when* to attest vs. refresh vs. retry lives in `GatewayAuthenticator`, not here. Tests
/// use a fake (`HomerGatewayTests/FakeAppAttestProvider.swift`).
public protocol AppAttestProviding: Sendable {
    /// `DCAppAttestService.shared.isSupported` - always false on the simulator (there is no
    /// Secure Enclave) and on a device without one. `GatewayClient` falls back to the dev token
    /// when this is false (TestFlight brief: "uses the dev token only when App Attest is
    /// unsupported").
    var isSupported: Bool { get }
    /// Generates a new attestation key and returns its key id (base64 of SHA256 of the key's
    /// public key - Apple's own documentation).
    func generateKey() async throws -> String
    /// Attests `keyId` over `clientDataHash` (SHA256 of a gateway-issued challenge's exact
    /// bytes) - returns the CBOR attestation object to send to POST /v1/auth/attest.
    func attestKey(_ keyId: String, clientDataHash: Data) async throws -> Data
    /// Signs `clientDataHash` with the already-attested key `keyId` - returns the CBOR
    /// assertion to send to POST /v1/auth/refresh.
    func generateAssertion(_ keyId: String, clientDataHash: Data) async throws -> Data
}

/// The real implementation. Every call forwards directly to `DCAppAttestService.shared` with no
/// logic of its own.
public struct RealAppAttestProvider: AppAttestProviding {
    public init() {}

    public var isSupported: Bool {
        DCAppAttestService.shared.isSupported
    }

    public func generateKey() async throws -> String {
        try await DCAppAttestService.shared.generateKey()
    }

    public func attestKey(_ keyId: String, clientDataHash: Data) async throws -> Data {
        try await DCAppAttestService.shared.attestKey(keyId, clientDataHash: clientDataHash)
    }

    public func generateAssertion(_ keyId: String, clientDataHash: Data) async throws -> Data {
        try await DCAppAttestService.shared.generateAssertion(keyId, clientDataHash: clientDataHash)
    }
}
