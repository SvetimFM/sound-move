// GENERATED FILE - do not edit.
// Source: schemas/common/SeparateChoice.schema.json

import Foundation

/// The household saw the whole line at home, withdrew that observation, or explicitly put the line back on the shipment list without asserting pickup.
public enum SeparateChoice: Codable, Hashable, Sendable {
    case here
    case apart
    case shipment
    case unrecognized(String)

    public static let allKnown: [SeparateChoice] = [.here, .apart, .shipment]

    public var rawValue: String {
        switch self {
        case .here: return "here"
        case .apart: return "apart"
        case .shipment: return "shipment"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "here": self = .here
        case "apart": self = .apart
        case "shipment": self = .shipment
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = SeparateChoice(rawValue: raw)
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
