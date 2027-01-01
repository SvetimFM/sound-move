// GENERATED FILE - do not edit.
// Source: schemas/common/ItemDisposition.schema.json

import Foundation

/// What will happen to an item for this move (docs/glossary.md Manifest). `undecided` is the default from the moment an item is added, and counts as `move` for every total and fit calculation until the user says otherwise (docs/briefs/phase-2b-make-everything-fit.md).
public enum ItemDisposition: Codable, Hashable, Sendable {
    case move
    case sell
    case donate
    case storage
    case discard
    case undecided
    case unrecognized(String)

    public static let allKnown: [ItemDisposition] = [.move, .sell, .donate, .storage, .discard, .undecided]

    public var rawValue: String {
        switch self {
        case .move: return "move"
        case .sell: return "sell"
        case .donate: return "donate"
        case .storage: return "storage"
        case .discard: return "discard"
        case .undecided: return "undecided"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "move": self = .move
        case "sell": self = .sell
        case "donate": self = .donate
        case "storage": self = .storage
        case "discard": self = .discard
        case "undecided": self = .undecided
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = ItemDisposition(rawValue: raw)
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
