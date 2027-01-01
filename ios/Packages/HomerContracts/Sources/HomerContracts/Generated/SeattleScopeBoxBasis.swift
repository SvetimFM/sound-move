// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleScope.schema.json

import Foundation

/// Current source for the household box count when several are available.
public enum SeattleScopeBoxBasis: Codable, Hashable, Sendable {
    case numbered
    case manual
    case unrecognized(String)

    public static let allKnown: [SeattleScopeBoxBasis] = [.numbered, .manual]

    public var rawValue: String {
        switch self {
        case .numbered: return "numbered"
        case .manual: return "manual"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "numbered": self = .numbered
        case "manual": self = .manual
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = SeattleScopeBoxBasis(rawValue: raw)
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
