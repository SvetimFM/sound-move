// GENERATED FILE - do not edit.
// Source: schemas/common/SeattlePiece.schema.json

import Foundation

/// How to identify this line during the move.
public enum SeattlePieceType: Codable, Hashable, Sendable {
    case box
    case item
    case unrecognized(String)

    public static let allKnown: [SeattlePieceType] = [.box, .item]

    public var rawValue: String {
        switch self {
        case .box: return "box"
        case .item: return "item"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "box": self = .box
        case "item": self = .item
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = SeattlePieceType(rawValue: raw)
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
