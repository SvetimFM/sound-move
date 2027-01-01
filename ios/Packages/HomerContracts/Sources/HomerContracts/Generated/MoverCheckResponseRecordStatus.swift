// GENERATED FILE - do not edit.
// Source: schemas/gateway/MoverCheckResponse.schema.json

import Foundation

/// `found`, `not_found` when FMCSA has no such number, `not_checked` when there was no number to look up, `unavailable` when FMCSA did not answer.
public enum MoverCheckResponseRecordStatus: Codable, Hashable, Sendable {
    case found
    case notFound
    case notChecked
    case unavailable
    case unrecognized(String)

    public static let allKnown: [MoverCheckResponseRecordStatus] = [.found, .notFound, .notChecked, .unavailable]

    public var rawValue: String {
        switch self {
        case .found: return "found"
        case .notFound: return "not_found"
        case .notChecked: return "not_checked"
        case .unavailable: return "unavailable"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "found": self = .found
        case "not_found": self = .notFound
        case "not_checked": self = .notChecked
        case "unavailable": self = .unavailable
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverCheckResponseRecordStatus(rawValue: raw)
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
