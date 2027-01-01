// GENERATED FILE - do not edit.
// Source: schemas/common/SeattlePiece.schema.json

import Foundation

/// Only items marked move travel with this shipment.
public enum SeattlePieceDisposition: Codable, Hashable, Sendable {
    case move
    case donate
    case sell
    case storage
    case discard
    case unrecognized(String)

    public static let allKnown: [SeattlePieceDisposition] = [.move, .donate, .sell, .storage, .discard]

    public var rawValue: String {
        switch self {
        case .move: return "move"
        case .donate: return "donate"
        case .sell: return "sell"
        case .storage: return "storage"
        case .discard: return "discard"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "move": self = .move
        case "donate": self = .donate
        case "sell": self = .sell
        case "storage": self = .storage
        case "discard": self = .discard
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = SeattlePieceDisposition(rawValue: raw)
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
