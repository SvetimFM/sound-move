// GENERATED FILE - do not edit.
// Source: schemas/gateway/GatewayAttemptOutcome.schema.json

import Foundation

/// How one router candidate's attempt at a task ended (docs/architecture/ai-layer.md, "Cost and latency accounting"). `valid` means the first call produced schema-valid, verified output; `repaired` means it took the one repair call to get there; `escalated` means the candidate never produced valid output and the router moved to the next candidate; `failed` means it never produced valid output and was the last candidate. `inconsistent` means the last schema-valid response failed verification and requires review.
public enum GatewayAttemptOutcome: Codable, Hashable, Sendable {
    case valid
    case repaired
    case escalated
    case failed
    case inconsistent
    case unrecognized(String)

    public static let allKnown: [GatewayAttemptOutcome] = [.valid, .repaired, .escalated, .failed, .inconsistent]

    public var rawValue: String {
        switch self {
        case .valid: return "valid"
        case .repaired: return "repaired"
        case .escalated: return "escalated"
        case .failed: return "failed"
        case .inconsistent: return "inconsistent"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "valid": self = .valid
        case "repaired": self = .repaired
        case "escalated": self = .escalated
        case "failed": self = .failed
        case "inconsistent": self = .inconsistent
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = GatewayAttemptOutcome(rawValue: raw)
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
