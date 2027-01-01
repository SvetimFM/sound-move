// GENERATED FILE - do not edit.
// Source: schemas/common/Color.schema.json

import Foundation
import HomerContracts

/// Test fixture: a standalone, reused enum.
public enum Color: Codable, Hashable, Sendable {
    case red
    case green
    case blue
    case unrecognized(String)

    public static let allKnown: [Color] = [.red, .green, .blue]

    public var rawValue: String {
        switch self {
        case .red: return "red"
        case .green: return "green"
        case .blue: return "blue"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "red": self = .red
        case "green": self = .green
        case "blue": self = .blue
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = Color(rawValue: raw)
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
