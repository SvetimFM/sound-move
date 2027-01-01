// GENERATED FILE - do not edit.
// Source: schemas/common/ReleaseReport.schema.json

import Foundation

/// What the resident observed. A delay or no reply is distinct from an explicit refusal.
public enum ReleaseReportKind: Codable, Hashable, Sendable {
    case late
    case noReply
    case deliveryRefused
    case locationRefused
    case bothRefused
    case unrecognized(String)

    public static let allKnown: [ReleaseReportKind] = [.late, .noReply, .deliveryRefused, .locationRefused, .bothRefused]

    public var rawValue: String {
        switch self {
        case .late: return "late"
        case .noReply: return "no_reply"
        case .deliveryRefused: return "delivery_refused"
        case .locationRefused: return "location_refused"
        case .bothRefused: return "both_refused"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "late": self = .late
        case "no_reply": self = .noReply
        case "delivery_refused": self = .deliveryRefused
        case "location_refused": self = .locationRefused
        case "both_refused": self = .bothRefused
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = ReleaseReportKind(rawValue: raw)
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
