// GENERATED FILE - do not edit.
// Source: schemas/ai/InventoryFromCaptureImage.schema.json

import Foundation

/// The image's encoding. Always "image_jpeg" in this phase: the app converts any HEIC source before sending, since the provider's vision input does not accept HEIC.
public enum InventoryFromCaptureImageMediaType: Codable, Hashable, Sendable {
    case imageJpeg
    case unrecognized(String)

    public static let allKnown: [InventoryFromCaptureImageMediaType] = [.imageJpeg]

    public var rawValue: String {
        switch self {
        case .imageJpeg: return "image_jpeg"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "image_jpeg": self = .imageJpeg
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = InventoryFromCaptureImageMediaType(rawValue: raw)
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
