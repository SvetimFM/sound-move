// GENERATED FILE - do not edit.
// Source: schemas/common/StreamType.schema.json

import Foundation

/// Which kind of event-sourced aggregate an EventEnvelope belongs to. See docs/architecture/domain-model.md for what each stream holds and how long it lives.
public enum StreamType: Codable, Hashable, Sendable {
    case household
    case move
    case item
    case document
    case claim
    case capture
    case box
    case moveEntry
    case unrecognized(String)

    public static let allKnown: [StreamType] = [.household, .move, .item, .document, .claim, .capture, .box, .moveEntry]

    public var rawValue: String {
        switch self {
        case .household: return "household"
        case .move: return "move"
        case .item: return "item"
        case .document: return "document"
        case .claim: return "claim"
        case .capture: return "capture"
        case .box: return "box"
        case .moveEntry: return "move_entry"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "household": self = .household
        case "move": self = .move
        case "item": self = .item
        case "document": self = .document
        case "claim": self = .claim
        case "capture": self = .capture
        case "box": self = .box
        case "move_entry": self = .moveEntry
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = StreamType(rawValue: raw)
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
