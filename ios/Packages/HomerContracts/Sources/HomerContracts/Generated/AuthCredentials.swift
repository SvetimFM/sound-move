// GENERATED FILE - do not edit.
// Source: schemas/gateway/AuthCredentials.schema.json

import Foundation

/// The response to both POST /v1/auth/attest and POST /v1/auth/refresh (ADR-0008): a fresh access token for calling task and lookup routes, plus a fresh refresh credential to store in place of the one just spent. Neither is stored by the gateway - both are compact, MACed, self-contained tokens.
public struct AuthCredentials: Codable, Hashable, Sendable {
    /// Bearer token for POST /v1/tasks/* and POST /v1/lookups/* for the next 30 minutes.
    public let accessToken: String
    /// When accessToken stops being accepted (30 minutes after issuance - ADR-0008).
    public let accessExpiresAt: Date
    /// Replaces whatever refresh credential the app had stored; carries the attested public key, key id and the counter last seen, MACed by the gateway.
    public let refreshCredential: String

    public init(accessToken: String, accessExpiresAt: Date, refreshCredential: String) {
        self.accessToken = accessToken
        self.accessExpiresAt = accessExpiresAt
        self.refreshCredential = refreshCredential
    }

    private enum CodingKeys: String, CodingKey {
        case accessToken
        case accessExpiresAt
        case refreshCredential
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.accessToken = try container.decode(String.self, forKey: .accessToken)
        self.accessExpiresAt = try container.decode(Date.self, forKey: .accessExpiresAt)
        self.refreshCredential = try container.decode(String.self, forKey: .refreshCredential)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(accessToken, forKey: .accessToken)
        try container.encode(accessExpiresAt, forKey: .accessExpiresAt)
        try container.encode(refreshCredential, forKey: .refreshCredential)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.accessToken
            if v0.count < 1 {
                throw ValidationError(pointer: "/accessToken", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 4000 {
                throw ValidationError(pointer: "/accessToken", keyword: "maxLength", message: "expected at most 4000 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9+/=_.-]+$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/accessToken", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9+/=_.-]+$")
            }
        }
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
    }
}
