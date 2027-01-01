// GENERATED FILE - do not edit.
// Source: schemas/gateway/AuthChallengeResponse.schema.json

import Foundation

/// The response to POST /v1/auth/challenge (ADR-0008): a fresh, short-lived challenge the app attests or asserts over. Stateless and MACed by the gateway - never stored, only verified when presented back.
public struct AuthChallengeResponse: Codable, Hashable, Sendable {
    /// A compact, versioned, MACed token (base64/base64url alphabet) carrying a random nonce and this challenge's own expiry. The app passes it back unmodified to POST /v1/auth/attest or POST /v1/auth/refresh, computing SHA256(challenge) as App Attest's clientDataHash.
    public let challenge: String
    /// When this challenge stops being accepted (5 minutes after issuance - ADR-0008).
    public let expiresAt: Date

    public init(challenge: String, expiresAt: Date) {
        self.challenge = challenge
        self.expiresAt = expiresAt
    }

    private enum CodingKeys: String, CodingKey {
        case challenge
        case expiresAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.challenge = try container.decode(String.self, forKey: .challenge)
        self.expiresAt = try container.decode(Date.self, forKey: .expiresAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(challenge, forKey: .challenge)
        try container.encode(expiresAt, forKey: .expiresAt)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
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
