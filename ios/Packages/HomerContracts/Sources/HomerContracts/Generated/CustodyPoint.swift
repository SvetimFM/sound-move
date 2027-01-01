// GENERATED FILE - do not edit.
// Source: schemas/common/CustodyPoint.schema.json

import Foundation

/// Where in a move a capture or observation was taken: before the move while surveying, as items are picked up, while in transit, at delivery, sometime after the move, or another point.
public enum CustodyPoint: Codable, Hashable, Sendable {
    case survey
    case pickup
    case inTransit
    case delivery
    case postMove
    case other
    case unrecognized(String)

    public static let allKnown: [CustodyPoint] = [.survey, .pickup, .inTransit, .delivery, .postMove, .other]

    public var rawValue: String {
        switch self {
        case .survey: return "survey"
        case .pickup: return "pickup"
        case .inTransit: return "in_transit"
        case .delivery: return "delivery"
        case .postMove: return "post_move"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "survey": self = .survey
        case "pickup": self = .pickup
        case "in_transit": self = .inTransit
        case "delivery": self = .delivery
        case "post_move": self = .postMove
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CustodyPoint(rawValue: raw)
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
