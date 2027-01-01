// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleObservation.schema.json

import Foundation

/// State observed by the user.
public enum SeattleObservationStatus: Codable, Hashable, Sendable {
    case loaded
    case withheld
    case received
    case damaged
    case missing
    case unchecked
    case unrecognized(String)

    public static let allKnown: [SeattleObservationStatus] = [.loaded, .withheld, .received, .damaged, .missing, .unchecked]

    public var rawValue: String {
        switch self {
        case .loaded: return "loaded"
        case .withheld: return "withheld"
        case .received: return "received"
        case .damaged: return "damaged"
        case .missing: return "missing"
        case .unchecked: return "unchecked"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "loaded": self = .loaded
        case "withheld": self = .withheld
        case "received": self = .received
        case "damaged": self = .damaged
        case "missing": self = .missing
        case "unchecked": self = .unchecked
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = SeattleObservationStatus(rawValue: raw)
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
