// GENERATED FILE - do not edit.
// Source: schemas/common/Extractor.schema.json

import Foundation

/// The category of extractor. `model` is an AI task run through packages/ai, `rule` is deterministic code, and `human` is a household member's direct input or decision.
public enum ExtractorKind: Codable, Hashable, Sendable {
    case model
    case rule
    case human
    case unrecognized(String)

    public static let allKnown: [ExtractorKind] = [.model, .rule, .human]

    public var rawValue: String {
        switch self {
        case .model: return "model"
        case .rule: return "rule"
        case .human: return "human"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "model": self = .model
        case "rule": self = .rule
        case "human": self = .human
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = ExtractorKind(rawValue: raw)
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
