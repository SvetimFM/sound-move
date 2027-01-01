// GENERATED FILE - do not edit.
// Source: schemas/gateway/AuthErrorCode.schema.json

import Foundation

/// A machine-readable reason one of POST /v1/auth/{challenge,attest,refresh} rejected a request (correctness review, TestFlight fix round 1). The human `error` string in AuthError may change wording; this is what client code switches on. `challenge_invalid` covers a malformed, tampered or expired challenge; `challenge_replayed` means that exact challenge was already used once (ADR-0008: "a challenge works once"). Both mean: fetch a new challenge and retry once. `credential_invalid` means the presented refreshCredential itself is no good (tampered, unknown secret, or a development-environment credential rejected because GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT is off) - discard it and attest fresh. `assertion_invalid` means the App Attest assertion itself failed to verify against the stored credential - also discard and attest fresh. `attestation_invalid` means the App Attest attestation itself failed to verify - discard the generated key and attest again with a new one.
public enum AuthErrorCode: Codable, Hashable, Sendable {
    case challengeInvalid
    case challengeReplayed
    case credentialInvalid
    case assertionInvalid
    case attestationInvalid
    case unrecognized(String)

    public static let allKnown: [AuthErrorCode] = [.challengeInvalid, .challengeReplayed, .credentialInvalid, .assertionInvalid, .attestationInvalid]

    public var rawValue: String {
        switch self {
        case .challengeInvalid: return "challenge_invalid"
        case .challengeReplayed: return "challenge_replayed"
        case .credentialInvalid: return "credential_invalid"
        case .assertionInvalid: return "assertion_invalid"
        case .attestationInvalid: return "attestation_invalid"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "challenge_invalid": self = .challengeInvalid
        case "challenge_replayed": self = .challengeReplayed
        case "credential_invalid": self = .credentialInvalid
        case "assertion_invalid": self = .assertionInvalid
        case "attestation_invalid": self = .attestationInvalid
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = AuthErrorCode(rawValue: raw)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    /// An unrecognized value is always invalid to write, even though decoding it succeeds
    /// (schemas/README.md "Validation in each language"): a case this app version does not
    /// know cannot have been a value it chose deliberately.
    public func validate() throws {
        if case .unrecognized(let raw) = self {
            throw ValidationError(pointer: "", keyword: "enum", message: "unrecognized value \(raw)")
        }
    }
}
