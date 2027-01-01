// GENERATED FILE - do not edit.
// Source: schemas/events/MovePlanSelected.schema.json

import Foundation

/// Who packs the belongings.
public enum MovePlanSelectedPacking: Codable, Hashable, Sendable {
    case household
    case mover
    case shared
    case unrecognized(String)

    public static let allKnown: [MovePlanSelectedPacking] = [.household, .mover, .shared]

    public var rawValue: String {
        switch self {
        case .household: return "household"
        case .mover: return "mover"
        case .shared: return "shared"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "household": self = .household
        case "mover": self = .mover
        case "shared": self = .shared
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MovePlanSelectedPacking(rawValue: raw)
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
