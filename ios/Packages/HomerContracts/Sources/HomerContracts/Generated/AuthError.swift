// GENERATED FILE - do not edit.
// Source: schemas/gateway/AuthError.schema.json

import Foundation

/// The 401 response body from POST /v1/auth/{challenge,attest,refresh} (correctness review, TestFlight fix round 1). Every other error status from these routes (400 validation, 413 too large, 429 rate limited, 503 unavailable) keeps the plain { error } shape every other gateway route uses - only a 401 from these three routes carries this machine-readable code, so a client can tell a stale challenge (fetch a new one and retry once) apart from a rejected key (discard it and attest again) without parsing the human-readable message.
public struct AuthError: Codable, Hashable, Sendable {
    /// A human-readable summary - never includes the attestation, assertion, challenge or any credential bytes.
    public let error: String
    /// Which of the five reasons this 401 was - see AuthErrorCode.
    public let code: AuthErrorCode

    public init(error: String, code: AuthErrorCode) {
        self.error = error
        self.code = code
    }

    private enum CodingKeys: String, CodingKey {
        case error
        case code
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.error = try container.decode(String.self, forKey: .error)
        self.code = try container.decode(AuthErrorCode.self, forKey: .code)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(error, forKey: .error)
        try container.encode(code, forKey: .code)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.error
            if v0.count < 1 {
                throw ValidationError(pointer: "/error", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 200 {
                throw ValidationError(pointer: "/error", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.code
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/code")
            }
        }
    }
}
