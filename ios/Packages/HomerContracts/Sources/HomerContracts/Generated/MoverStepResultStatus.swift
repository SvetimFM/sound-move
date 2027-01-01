// GENERATED FILE - do not edit.
// Source: schemas/gateway/MoverStepResult.schema.json

import Foundation

/// `done` means Swytchcode allowed it and it ran. `blocked` means a rule stopped it before anything left. `drafted` means it was allowed but is left for the person to send. `failed` means it was allowed and the other side did not answer.
public enum MoverStepResultStatus: Codable, Hashable, Sendable {
    case done
    case blocked
    case drafted
    case failed
    case unrecognized(String)

    public static let allKnown: [MoverStepResultStatus] = [.done, .blocked, .drafted, .failed]

    public var rawValue: String {
        switch self {
        case .done: return "done"
        case .blocked: return "blocked"
        case .drafted: return "drafted"
        case .failed: return "failed"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "done": self = .done
        case "blocked": self = .blocked
        case "drafted": self = .drafted
        case "failed": self = .failed
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverStepResultStatus(rawValue: raw)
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
