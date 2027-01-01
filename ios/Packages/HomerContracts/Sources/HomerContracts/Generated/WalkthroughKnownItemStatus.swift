// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughKnownItem.schema.json

import Foundation

/// Where this item stands in the household review flow: "proposed" (not yet reviewed by the user), "confirmed" (the user accepted it), "measured" (RoomPlan measured it directly), or "rejected" (the user declined it - still sent back so the model does not propose it again).
public enum WalkthroughKnownItemStatus: Codable, Hashable, Sendable {
    case proposed
    case confirmed
    case measured
    case rejected
    case unrecognized(String)

    public static let allKnown: [WalkthroughKnownItemStatus] = [.proposed, .confirmed, .measured, .rejected]

    public var rawValue: String {
        switch self {
        case .proposed: return "proposed"
        case .confirmed: return "confirmed"
        case .measured: return "measured"
        case .rejected: return "rejected"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "proposed": self = .proposed
        case "confirmed": self = .confirmed
        case "measured": self = .measured
        case "rejected": self = .rejected
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = WalkthroughKnownItemStatus(rawValue: raw)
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
