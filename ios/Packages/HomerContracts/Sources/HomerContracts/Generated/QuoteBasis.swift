// GENERATED FILE - do not edit.
// Source: schemas/ai/QuoteBasis.schema.json

import Foundation

/// What a moving quote's total is primarily calculated on. `weight` and `volume` are shipment-size based; `flat_rate` is a single fixed price regardless of size; `hourly` is a local/hourly-rate job. `unknown` means the document does not state this.
public enum QuoteBasis: Codable, Hashable, Sendable {
    case weight
    case volume
    case flatRate
    case hourly
    case unknown
    case unrecognized(String)

    public static let allKnown: [QuoteBasis] = [.weight, .volume, .flatRate, .hourly, .unknown]

    public var rawValue: String {
        switch self {
        case .weight: return "weight"
        case .volume: return "volume"
        case .flatRate: return "flat_rate"
        case .hourly: return "hourly"
        case .unknown: return "unknown"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "weight": self = .weight
        case "volume": self = .volume
        case "flat_rate": self = .flatRate
        case "hourly": self = .hourly
        case "unknown": self = .unknown
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = QuoteBasis(rawValue: raw)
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
