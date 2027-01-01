// GENERATED FILE - do not edit.
// Source: schemas/ai/VendorRole.schema.json

import Foundation

/// A moving-quote vendor's role (docs/glossary.md, US moving terms: Carrier, Broker). `unknown` means the document does not make the role clear.
public enum VendorRole: Codable, Hashable, Sendable {
    case carrier
    case broker
    case unknown
    case unrecognized(String)

    public static let allKnown: [VendorRole] = [.carrier, .broker, .unknown]

    public var rawValue: String {
        switch self {
        case .carrier: return "carrier"
        case .broker: return "broker"
        case .unknown: return "unknown"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "carrier": self = .carrier
        case "broker": self = .broker
        case "unknown": self = .unknown
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = VendorRole(rawValue: raw)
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
