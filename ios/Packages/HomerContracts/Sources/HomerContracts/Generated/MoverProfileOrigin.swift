// GENERATED FILE - do not edit.
// Source: schemas/common/MoverProfile.schema.json

import Foundation

/// How this lead reached the resident. An official directory can provide a name before the service-specific check.
public enum MoverProfileOrigin: Codable, Hashable, Sendable {
    case stateDirectory
    case federalDirectory
    case referral
    case incoming
    case other
    case unrecognized(String)

    public static let allKnown: [MoverProfileOrigin] = [.stateDirectory, .federalDirectory, .referral, .incoming, .other]

    public var rawValue: String {
        switch self {
        case .stateDirectory: return "state_directory"
        case .federalDirectory: return "federal_directory"
        case .referral: return "referral"
        case .incoming: return "incoming"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "state_directory": self = .stateDirectory
        case "federal_directory": self = .federalDirectory
        case "referral": self = .referral
        case "incoming": self = .incoming
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverProfileOrigin(rawValue: raw)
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
