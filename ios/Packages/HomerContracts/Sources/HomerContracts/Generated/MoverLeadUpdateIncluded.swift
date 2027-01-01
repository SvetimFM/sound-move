// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadUpdate.schema.json

import Foundation

/// Optional groups confirmed in a request, recorded without their contents.
public enum MoverLeadUpdateIncluded: Codable, Hashable, Sendable {
    case cities
    case windows
    case access
    case quantities
    case services
    case unrecognized(String)

    public static let allKnown: [MoverLeadUpdateIncluded] = [.cities, .windows, .access, .quantities, .services]

    public var rawValue: String {
        switch self {
        case .cities: return "cities"
        case .windows: return "windows"
        case .access: return "access"
        case .quantities: return "quantities"
        case .services: return "services"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "cities": self = .cities
        case "windows": self = .windows
        case "access": self = .access
        case "quantities": self = .quantities
        case "services": self = .services
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverLeadUpdateIncluded(rawValue: raw)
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
