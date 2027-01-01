// GENERATED FILE - do not edit.
// Source: schemas/common/ReleaseContact.schema.json

import Foundation

/// What the resident recorded.
public enum ReleaseContactKind: Codable, Hashable, Sendable {
    case office
    case agency
    case refusal
    case location
    case promise
    case partial
    case released
    case correction
    case other
    case unrecognized(String)

    public static let allKnown: [ReleaseContactKind] = [.office, .agency, .refusal, .location, .promise, .partial, .released, .correction, .other]

    public var rawValue: String {
        switch self {
        case .office: return "office"
        case .agency: return "agency"
        case .refusal: return "refusal"
        case .location: return "location"
        case .promise: return "promise"
        case .partial: return "partial"
        case .released: return "released"
        case .correction: return "correction"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "office": self = .office
        case "agency": self = .agency
        case "refusal": self = .refusal
        case "location": self = .location
        case "promise": self = .promise
        case "partial": self = .partial
        case "released": self = .released
        case "correction": self = .correction
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = ReleaseContactKind(rawValue: raw)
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
