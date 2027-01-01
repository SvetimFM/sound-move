// GENERATED FILE - do not edit.
// Source: schemas/gateway/AuthRefreshRequest.schema.json

import Foundation

/// The request body for POST /v1/auth/refresh (ADR-0008): trades a stored refresh credential plus a fresh App Attest assertion for a new access token and refresh credential.
public struct AuthRefreshRequest: Codable, Hashable, Sendable {
    /// The compact, MACed refresh credential the app stored in the Keychain from a previous attest or refresh response - carries the attested public key, key id and last-seen counter, never trusted without its MAC verifying.
    public let refreshCredential: String
    /// The CBOR assertion DCAppAttestService.generateAssertion(_:clientDataHash:) returned (base64) - { signature, authenticatorData }, signed by the attested key over this challenge.
    public let assertion: String
    /// The exact challenge token returned by POST /v1/auth/challenge that this assertion was computed over.
    public let challenge: String

    public init(refreshCredential: String, assertion: String, challenge: String) {
        self.refreshCredential = refreshCredential
        self.assertion = assertion
        self.challenge = challenge
    }

    private enum CodingKeys: String, CodingKey {
        case refreshCredential
        case assertion
        case challenge
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.refreshCredential = try container.decode(String.self, forKey: .refreshCredential)
        self.assertion = try container.decode(String.self, forKey: .assertion)
        self.challenge = try container.decode(String.self, forKey: .challenge)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(refreshCredential, forKey: .refreshCredential)
        try container.encode(assertion, forKey: .assertion)
        try container.encode(challenge, forKey: .challenge)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.refreshCredential
            if v0.count < 1 {
                throw ValidationError(pointer: "/refreshCredential", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 4000 {
                throw ValidationError(pointer: "/refreshCredential", keyword: "maxLength", message: "expected at most 4000 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9+/=_.-]+$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/refreshCredential", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9+/=_.-]+$")
            }
        }
        do {
            let v0 = self.assertion
            if v0.count < 1 {
                throw ValidationError(pointer: "/assertion", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 4000 {
                throw ValidationError(pointer: "/assertion", keyword: "maxLength", message: "expected at most 4000 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9+/=_.-]+$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/assertion", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9+/=_.-]+$")
            }
        }
        do {
            let v0 = self.challenge
            if v0.count < 1 {
                throw ValidationError(pointer: "/challenge", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 2000 {
                throw ValidationError(pointer: "/challenge", keyword: "maxLength", message: "expected at most 2000 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9+/=_.-]+$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/challenge", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9+/=_.-]+$")
            }
        }
    }
}
