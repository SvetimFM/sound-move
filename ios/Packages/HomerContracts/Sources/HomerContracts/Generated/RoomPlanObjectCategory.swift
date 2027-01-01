// GENERATED FILE - do not edit.
// Source: schemas/common/RoomPlanObject.schema.json

import Foundation

/// The kind of object RoomPlan recognized. "other" covers any category this app version does not know by name, including a future RoomPlan category - never fails the scan over an unrecognized value.
public enum RoomPlanObjectCategory: Codable, Hashable, Sendable {
    case storage
    case refrigerator
    case stove
    case bed
    case sink
    case washerDryer
    case toilet
    case bathtub
    case oven
    case dishwasher
    case table
    case sofa
    case chair
    case fireplace
    case television
    case stairs
    case other
    case unrecognized(String)

    public static let allKnown: [RoomPlanObjectCategory] = [.storage, .refrigerator, .stove, .bed, .sink, .washerDryer, .toilet, .bathtub, .oven, .dishwasher, .table, .sofa, .chair, .fireplace, .television, .stairs, .other]

    public var rawValue: String {
        switch self {
        case .storage: return "storage"
        case .refrigerator: return "refrigerator"
        case .stove: return "stove"
        case .bed: return "bed"
        case .sink: return "sink"
        case .washerDryer: return "washer_dryer"
        case .toilet: return "toilet"
        case .bathtub: return "bathtub"
        case .oven: return "oven"
        case .dishwasher: return "dishwasher"
        case .table: return "table"
        case .sofa: return "sofa"
        case .chair: return "chair"
        case .fireplace: return "fireplace"
        case .television: return "television"
        case .stairs: return "stairs"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "storage": self = .storage
        case "refrigerator": self = .refrigerator
        case "stove": self = .stove
        case "bed": self = .bed
        case "sink": self = .sink
        case "washer_dryer": self = .washerDryer
        case "toilet": self = .toilet
        case "bathtub": self = .bathtub
        case "oven": self = .oven
        case "dishwasher": self = .dishwasher
        case "table": self = .table
        case "sofa": self = .sofa
        case "chair": self = .chair
        case "fireplace": self = .fireplace
        case "television": self = .television
        case "stairs": self = .stairs
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = RoomPlanObjectCategory(rawValue: raw)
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
