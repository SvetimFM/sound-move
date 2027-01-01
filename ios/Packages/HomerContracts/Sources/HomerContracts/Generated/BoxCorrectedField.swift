// GENERATED FILE - do not edit.
// Source: schemas/events/BoxCorrected.schema.json

import Foundation

/// Which field was corrected. `room_id`'s value is the new room's id, as text.
public enum BoxCorrectedField: Codable, Hashable, Sendable {
    case number
    case roomId
    case contentsSummary
    case fragile
    case unrecognized(String)

    public static let allKnown: [BoxCorrectedField] = [.number, .roomId, .contentsSummary, .fragile]

    public var rawValue: String {
        switch self {
        case .number: return "number"
        case .roomId: return "room_id"
        case .contentsSummary: return "contents_summary"
        case .fragile: return "fragile"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "number": self = .number
        case "room_id": self = .roomId
        case "contents_summary": self = .contentsSummary
        case "fragile": self = .fragile
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = BoxCorrectedField(rawValue: raw)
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
