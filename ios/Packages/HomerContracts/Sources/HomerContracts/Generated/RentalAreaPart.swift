// GENERATED FILE - do not edit.
// Source: schemas/common/RentalArea.schema.json

import Foundation

/// Part of the room checked or identified as inaccessible or absent.
public enum RentalAreaPart: Codable, Hashable, Sendable {
    case walls
    case floor
    case ceiling
    case doors
    case windows
    case counters
    case water
    case appliances
    case fixtures
    case furniture
    case other
    case unrecognized(String)

    public static let allKnown: [RentalAreaPart] = [.walls, .floor, .ceiling, .doors, .windows, .counters, .water, .appliances, .fixtures, .furniture, .other]

    public var rawValue: String {
        switch self {
        case .walls: return "walls"
        case .floor: return "floor"
        case .ceiling: return "ceiling"
        case .doors: return "doors"
        case .windows: return "windows"
        case .counters: return "counters"
        case .water: return "water"
        case .appliances: return "appliances"
        case .fixtures: return "fixtures"
        case .furniture: return "furniture"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "walls": self = .walls
        case "floor": self = .floor
        case "ceiling": self = .ceiling
        case "doors": self = .doors
        case "windows": self = .windows
        case "counters": self = .counters
        case "water": self = .water
        case "appliances": self = .appliances
        case "fixtures": self = .fixtures
        case "furniture": self = .furniture
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = RentalAreaPart(rawValue: raw)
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
