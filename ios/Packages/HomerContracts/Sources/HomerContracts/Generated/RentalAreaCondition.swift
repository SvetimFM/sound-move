// GENERATED FILE - do not edit.
// Source: schemas/common/RentalArea.schema.json

import Foundation

/// What the resident could observe. Omission leaves an area unchecked.
public enum RentalAreaCondition: Codable, Hashable, Sendable {
    case clear
    case concern
    case blocked
    case absent
    case unrecognized(String)

    public static let allKnown: [RentalAreaCondition] = [.clear, .concern, .blocked, .absent]

    public var rawValue: String {
        switch self {
        case .clear: return "clear"
        case .concern: return "concern"
        case .blocked: return "blocked"
        case .absent: return "absent"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "clear": self = .clear
        case "concern": self = .concern
        case "blocked": self = .blocked
        case "absent": self = .absent
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = RentalAreaCondition(rawValue: raw)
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
