// GENERATED FILE - do not edit.
// Source: schemas/gateway/AuthAttestRequest.schema.json

import Foundation

/// The request body for POST /v1/auth/attest (ADR-0008): the app's first-run proof that it is a genuine install, over a challenge it just received. All three fields are base64.
public struct AuthAttestRequest: Codable, Hashable, Sendable {
    /// The App Attest key identifier DCAppAttestService.generateKey() returned (base64 of SHA256 of the key's public key).
    public let keyId: String
    /// The CBOR attestation object DCAppAttestService.attestKey(_:clientDataHash:) returned (base64) - fmt "apple-appattest", an attStmt.x5c certificate chain, and authData.
    public let attestation: String
    /// The exact challenge token returned by POST /v1/auth/challenge that this attestation was computed over.
    public let challenge: String

    public init(keyId: String, attestation: String, challenge: String) {
        self.keyId = keyId
        self.attestation = attestation
        self.challenge = challenge
    }

    private enum CodingKeys: String, CodingKey {
        case keyId
        case attestation
        case challenge
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.keyId = try container.decode(String.self, forKey: .keyId)
        self.attestation = try container.decode(String.self, forKey: .attestation)
        self.challenge = try container.decode(String.self, forKey: .challenge)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(keyId, forKey: .keyId)
        try container.encode(attestation, forKey: .attestation)
        try container.encode(challenge, forKey: .challenge)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.keyId
            if v0.count < 1 {
                throw ValidationError(pointer: "/keyId", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 100 {
                throw ValidationError(pointer: "/keyId", keyword: "maxLength", message: "expected at most 100 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9+/=_.-]+$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/keyId", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9+/=_.-]+$")
            }
        }
        do {
            let v0 = self.attestation
            if v0.count < 1 {
                throw ValidationError(pointer: "/attestation", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 20000 {
                throw ValidationError(pointer: "/attestation", keyword: "maxLength", message: "expected at most 20000 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9+/=_.-]+$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/attestation", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9+/=_.-]+$")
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
