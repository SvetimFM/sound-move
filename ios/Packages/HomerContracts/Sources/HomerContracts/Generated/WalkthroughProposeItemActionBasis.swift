// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughProposeItemAction.schema.json

import Foundation

/// "seen": actually visible in a frame this step or an earlier one - cite `frameIndex` (its evidence), and `boundingBox` too when you can give one. "inferred": not directly seen, inferred from context (cite `basisReason`).
public enum WalkthroughProposeItemActionBasis: Codable, Hashable, Sendable {
    case seen
    case inferred
    case unrecognized(String)

    public static let allKnown: [WalkthroughProposeItemActionBasis] = [.seen, .inferred]

    public var rawValue: String {
        switch self {
        case .seen: return "seen"
        case .inferred: return "inferred"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "seen": self = .seen
        case "inferred": self = .inferred
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = WalkthroughProposeItemActionBasis(rawValue: raw)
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
