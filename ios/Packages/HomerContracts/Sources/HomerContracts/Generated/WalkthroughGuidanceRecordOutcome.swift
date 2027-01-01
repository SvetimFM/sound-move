// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughGuidanceRecord.schema.json

import Foundation

/// "pending" (shown to the user, no response yet), "done" (the user followed it - new frames responding to it are coming or have arrived), or "skipped" (the user declined, or nothing more was offered).
public enum WalkthroughGuidanceRecordOutcome: Codable, Hashable, Sendable {
    case pending
    case done
    case skipped
    case unrecognized(String)

    public static let allKnown: [WalkthroughGuidanceRecordOutcome] = [.pending, .done, .skipped]

    public var rawValue: String {
        switch self {
        case .pending: return "pending"
        case .done: return "done"
        case .skipped: return "skipped"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "pending": self = .pending
        case "done": self = .done
        case "skipped": self = .skipped
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = WalkthroughGuidanceRecordOutcome(rawValue: raw)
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
