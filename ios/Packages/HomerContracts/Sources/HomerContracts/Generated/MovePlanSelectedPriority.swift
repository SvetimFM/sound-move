// GENERATED FILE - do not edit.
// Source: schemas/events/MovePlanSelected.schema.json

import Foundation

/// Most important constraint.
public enum MovePlanSelectedPriority: Codable, Hashable, Sendable {
    case cost
    case convenience
    case timing
    case unrecognized(String)

    public static let allKnown: [MovePlanSelectedPriority] = [.cost, .convenience, .timing]

    public var rawValue: String {
        switch self {
        case .cost: return "cost"
        case .convenience: return "convenience"
        case .timing: return "timing"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "cost": self = .cost
        case "convenience": self = .convenience
        case "timing": self = .timing
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MovePlanSelectedPriority(rawValue: raw)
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
