// GENERATED FILE - do not edit.
// Source: schemas/common/Actor.schema.json

import Foundation

/// The category of actor. `user` is a household member, `ai` is a model-driven pipeline, `system` is deterministic code acting on its own (for example a scheduled job), and `counterparty` is an external party such as a mover.
public enum ActorKind: Codable, Hashable, Sendable {
    case user
    case ai
    case system
    case counterparty
    case unrecognized(String)

    public static let allKnown: [ActorKind] = [.user, .ai, .system, .counterparty]

    public var rawValue: String {
        switch self {
        case .user: return "user"
        case .ai: return "ai"
        case .system: return "system"
        case .counterparty: return "counterparty"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "user": self = .user
        case "ai": self = .ai
        case "system": self = .system
        case "counterparty": self = .counterparty
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = ActorKind(rawValue: raw)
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
