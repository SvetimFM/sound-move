// GENERATED FILE - do not edit.
// Source: schemas/common/RoomPlanSurface.schema.json

import Foundation

/// What kind of surface this is.
public enum RoomPlanSurfaceKind: Codable, Hashable, Sendable {
    case wall
    case door
    case window
    case opening
    case unrecognized(String)

    public static let allKnown: [RoomPlanSurfaceKind] = [.wall, .door, .window, .opening]

    public var rawValue: String {
        switch self {
        case .wall: return "wall"
        case .door: return "door"
        case .window: return "window"
        case .opening: return "opening"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "wall": self = .wall
        case "door": self = .door
        case "window": self = .window
        case "opening": self = .opening
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = RoomPlanSurfaceKind(rawValue: raw)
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
