// GENERATED FILE - do not edit.
// Source: schemas/events/MoveSeparateRecorded.schema.json

import Foundation

/// Kind of inventory line.
public enum MoveSeparateRecordedSubject: Codable, Hashable, Sendable {
    case item
    case box
    case unrecognized(String)

    public static let allKnown: [MoveSeparateRecordedSubject] = [.item, .box]

    public var rawValue: String {
        switch self {
        case .item: return "item"
        case .box: return "box"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "item": self = .item
        case "box": self = .box
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoveSeparateRecordedSubject(rawValue: raw)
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
