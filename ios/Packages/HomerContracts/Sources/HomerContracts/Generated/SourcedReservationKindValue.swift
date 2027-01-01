// GENERATED FILE - do not edit.
// Source: schemas/ai/SourcedReservationKind.schema.json

import Foundation

/// One supported booking class.
public enum SourcedReservationKindValue: Codable, Hashable, Sendable {
    case truck
    case trailer
    case container
    case labor
    case storage
    case other
    case unrecognized(String)

    public static let allKnown: [SourcedReservationKindValue] = [.truck, .trailer, .container, .labor, .storage, .other]

    public var rawValue: String {
        switch self {
        case .truck: return "truck"
        case .trailer: return "trailer"
        case .container: return "container"
        case .labor: return "labor"
        case .storage: return "storage"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "truck": self = .truck
        case "trailer": self = .trailer
        case "container": self = .container
        case "labor": self = .labor
        case "storage": self = .storage
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = SourcedReservationKindValue(rawValue: raw)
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
