// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteStopDecision.schema.json

import Foundation

/// Only an explicit omit removes a stop. A missing or malformed window cannot be interpreted as an omission.
public enum QuoteStopDecisionOperation: Codable, Hashable, Sendable {
    case record
    case omit
    case unrecognized(String)

    public static let allKnown: [QuoteStopDecisionOperation] = [.record, .omit]

    public var rawValue: String {
        switch self {
        case .record: return "record"
        case .omit: return "omit"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "record": self = .record
        case "omit": self = .omit
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = QuoteStopDecisionOperation(rawValue: raw)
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
