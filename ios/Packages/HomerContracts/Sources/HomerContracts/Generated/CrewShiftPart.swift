// GENERATED FILE - do not edit.
// Source: schemas/common/CrewShift.schema.json

import Foundation

/// Part of the job this log covers.
public enum CrewShiftPart: Codable, Hashable, Sendable {
    case wholeMove
    case packing
    case pickup
    case delivery
    case unpacking
    case unrecognized(String)

    public static let allKnown: [CrewShiftPart] = [.wholeMove, .packing, .pickup, .delivery, .unpacking]

    public var rawValue: String {
        switch self {
        case .wholeMove: return "whole_move"
        case .packing: return "packing"
        case .pickup: return "pickup"
        case .delivery: return "delivery"
        case .unpacking: return "unpacking"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "whole_move": self = .wholeMove
        case "packing": self = .packing
        case "pickup": self = .pickup
        case "delivery": self = .delivery
        case "unpacking": self = .unpacking
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CrewShiftPart(rawValue: raw)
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
