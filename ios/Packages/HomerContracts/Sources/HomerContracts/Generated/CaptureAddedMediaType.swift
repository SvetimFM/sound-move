// GENERATED FILE - do not edit.
// Source: schemas/events/CaptureAdded.schema.json

import Foundation

/// The encoding of the stored plaintext content, before encryption. HEIC is preferred for a photo; JPEG is the fallback on a device or simulator without HEIC encoding. roomplan_summary is a JSON-encoded RoomPlanSummary, from an on-device RoomPlan scan, not an image at all.
public enum CaptureAddedMediaType: Codable, Hashable, Sendable {
    case heic
    case jpeg
    case roomplanSummary
    case unrecognized(String)

    public static let allKnown: [CaptureAddedMediaType] = [.heic, .jpeg, .roomplanSummary]

    public var rawValue: String {
        switch self {
        case .heic: return "heic"
        case .jpeg: return "jpeg"
        case .roomplanSummary: return "roomplan_summary"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "heic": self = .heic
        case "jpeg": self = .jpeg
        case "roomplan_summary": self = .roomplanSummary
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CaptureAddedMediaType(rawValue: raw)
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
