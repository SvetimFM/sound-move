// GENERATED FILE - do not edit.
// Source: schemas/common/MovingService.schema.json

import Foundation

/// A cost or access detail that needs comparable treatment across offers.
public enum MovingService: Codable, Hashable, Sendable {
    case stairs
    case elevator
    case longCarry
    case shuttle
    case assembly
    case packing
    case specialHandling
    case additionalStop
    case storage
    case waiting
    case protection
    case fuel
    case unrecognized(String)

    public static let allKnown: [MovingService] = [.stairs, .elevator, .longCarry, .shuttle, .assembly, .packing, .specialHandling, .additionalStop, .storage, .waiting, .protection, .fuel]

    public var rawValue: String {
        switch self {
        case .stairs: return "stairs"
        case .elevator: return "elevator"
        case .longCarry: return "long_carry"
        case .shuttle: return "shuttle"
        case .assembly: return "assembly"
        case .packing: return "packing"
        case .specialHandling: return "special_handling"
        case .additionalStop: return "additional_stop"
        case .storage: return "storage"
        case .waiting: return "waiting"
        case .protection: return "protection"
        case .fuel: return "fuel"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "stairs": self = .stairs
        case "elevator": self = .elevator
        case "long_carry": self = .longCarry
        case "shuttle": self = .shuttle
        case "assembly": self = .assembly
        case "packing": self = .packing
        case "special_handling": self = .specialHandling
        case "additional_stop": self = .additionalStop
        case "storage": self = .storage
        case "waiting": self = .waiting
        case "protection": self = .protection
        case "fuel": self = .fuel
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MovingService(rawValue: raw)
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
