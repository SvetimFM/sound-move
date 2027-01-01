// GENERATED FILE - do not edit.
// Source: schemas/events/MoveScopeRecorded.schema.json

import Foundation

/// Current source for the household box count when several are available.
public enum MoveScopeRecordedBoxBasis: Codable, Hashable, Sendable {
    case automatic
    case numbered
    case inventory
    case manual
    case unrecognized(String)

    public static let allKnown: [MoveScopeRecordedBoxBasis] = [.automatic, .numbered, .inventory, .manual]

    public var rawValue: String {
        switch self {
        case .automatic: return "automatic"
        case .numbered: return "numbered"
        case .inventory: return "inventory"
        case .manual: return "manual"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "automatic": self = .automatic
        case "numbered": self = .numbered
        case "inventory": self = .inventory
        case "manual": self = .manual
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoveScopeRecordedBoxBasis(rawValue: raw)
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
