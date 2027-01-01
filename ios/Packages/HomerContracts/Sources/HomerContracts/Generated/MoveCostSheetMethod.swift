// GENERATED FILE - do not edit.
// Source: schemas/common/MoveCostSheet.schema.json

import Foundation

/// How the household would move under this option.
public enum MoveCostSheetMethod: Codable, Hashable, Sendable {
    case professional
    case container
    case rental
    case selfMove
    case unrecognized(String)

    public static let allKnown: [MoveCostSheetMethod] = [.professional, .container, .rental, .selfMove]

    public var rawValue: String {
        switch self {
        case .professional: return "professional"
        case .container: return "container"
        case .rental: return "rental"
        case .selfMove: return "self_move"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "professional": self = .professional
        case "container": self = .container
        case "rental": self = .rental
        case "self_move": self = .selfMove
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoveCostSheetMethod(rawValue: raw)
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
