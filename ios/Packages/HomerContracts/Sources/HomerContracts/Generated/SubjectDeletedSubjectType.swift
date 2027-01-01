// GENERATED FILE - do not edit.
// Source: schemas/events/SubjectDeleted.schema.json

import Foundation

/// What kind of subject was deleted. Captures, documents, boxes, inventory items and individual move entries can be erased.
public enum SubjectDeletedSubjectType: Codable, Hashable, Sendable {
    case capture
    case document
    case box
    case moveEntry
    case item
    case unrecognized(String)

    public static let allKnown: [SubjectDeletedSubjectType] = [.capture, .document, .box, .moveEntry, .item]

    public var rawValue: String {
        switch self {
        case .capture: return "capture"
        case .document: return "document"
        case .box: return "box"
        case .moveEntry: return "move_entry"
        case .item: return "item"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "capture": self = .capture
        case "document": self = .document
        case "box": self = .box
        case "move_entry": self = .moveEntry
        case "item": self = .item
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = SubjectDeletedSubjectType(rawValue: raw)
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
