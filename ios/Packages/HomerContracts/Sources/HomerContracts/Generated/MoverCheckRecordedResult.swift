// GENERATED FILE - do not edit.
// Source: schemas/events/MoverCheckRecorded.schema.json

import Foundation

/// What the user found.
public enum MoverCheckRecordedResult: Codable, Hashable, Sendable {
    case matched
    case discrepancy
    case unresolved
    case unrecognized(String)

    public static let allKnown: [MoverCheckRecordedResult] = [.matched, .discrepancy, .unresolved]

    public var rawValue: String {
        switch self {
        case .matched: return "matched"
        case .discrepancy: return "discrepancy"
        case .unresolved: return "unresolved"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "matched": self = .matched
        case "discrepancy": self = .discrepancy
        case "unresolved": self = .unresolved
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverCheckRecordedResult(rawValue: raw)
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
