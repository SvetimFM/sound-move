// GENERATED FILE - do not edit.
// Source: schemas/events/MoveStageChanged.schema.json

import Foundation

/// Current phase.
public enum MoveStageChangedStage: Codable, Hashable, Sendable {
    case planning
    case pickup
    case transit
    case delivery
    case closed
    case unrecognized(String)

    public static let allKnown: [MoveStageChangedStage] = [.planning, .pickup, .transit, .delivery, .closed]

    public var rawValue: String {
        switch self {
        case .planning: return "planning"
        case .pickup: return "pickup"
        case .transit: return "transit"
        case .delivery: return "delivery"
        case .closed: return "closed"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "planning": self = .planning
        case "pickup": self = .pickup
        case "transit": self = .transit
        case "delivery": self = .delivery
        case "closed": self = .closed
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoveStageChangedStage(rawValue: raw)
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
