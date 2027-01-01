// GENERATED FILE - do not edit.
// Source: schemas/events/MoveOfferRecorded.schema.json

import Foundation

/// Whether this is an initial quote, draft change or accepted terms.
public enum MoveOfferRecordedKind: Codable, Hashable, Sendable {
    case estimate
    case proposed
    case agreed
    case unrecognized(String)

    public static let allKnown: [MoveOfferRecordedKind] = [.estimate, .proposed, .agreed]

    public var rawValue: String {
        switch self {
        case .estimate: return "estimate"
        case .proposed: return "proposed"
        case .agreed: return "agreed"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "estimate": self = .estimate
        case "proposed": self = .proposed
        case "agreed": self = .agreed
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoveOfferRecordedKind(rawValue: raw)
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
