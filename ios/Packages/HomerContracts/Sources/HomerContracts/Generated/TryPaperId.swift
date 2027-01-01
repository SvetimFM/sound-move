// GENERATED FILE - do not edit.
// Source: schemas/gateway/TryPaperId.schema.json

import Foundation

/// One of the made-up papers that Sound Move shows for practice.
public enum TryPaperId: Codable, Hashable, Sendable {
    case honest
    case hostile
    case hostileEs
    case unrecognized(String)

    public static let allKnown: [TryPaperId] = [.honest, .hostile, .hostileEs]

    public var rawValue: String {
        switch self {
        case .honest: return "honest"
        case .hostile: return "hostile"
        case .hostileEs: return "hostile_es"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "honest": self = .honest
        case "hostile": self = .hostile
        case "hostile_es": self = .hostileEs
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = TryPaperId(rawValue: raw)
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
