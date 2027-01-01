// GENERATED FILE - do not edit.
// Source: schemas/events/CaptureAdded.schema.json

import Foundation

/// Whether this capture came from the in-app camera, was imported from the photo library, or is an on-device RoomPlan scan. The simulator has no camera and no LiDAR, so its captures are always photo_library.
public enum CaptureAddedSource: Codable, Hashable, Sendable {
    case camera
    case photoLibrary
    case roomplanScan
    case unrecognized(String)

    public static let allKnown: [CaptureAddedSource] = [.camera, .photoLibrary, .roomplanScan]

    public var rawValue: String {
        switch self {
        case .camera: return "camera"
        case .photoLibrary: return "photo_library"
        case .roomplanScan: return "roomplan_scan"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "camera": self = .camera
        case "photo_library": self = .photoLibrary
        case "roomplan_scan": self = .roomplanScan
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CaptureAddedSource(rawValue: raw)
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
