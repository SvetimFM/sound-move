// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingGuidanceImage.schema.json

import Foundation

/// An optional photo of the item sent to the packing_guidance task, prepared the same way inventory_from_capture's photos are: downsampled so the long edge is at most 1568px, converted to JPEG, and stripped of metadata. The gateway re-checks the image's real dimensions against its own frame header, not just this declared widthPx/heightPx.
public struct PackingGuidanceImage: Codable, Hashable, Sendable {
    /// The image's encoding. Always "image_jpeg": the app converts any HEIC source before sending, since the provider's vision input does not accept HEIC.
    public let mediaType: PackingGuidanceImageMediaType
    /// The image bytes, base64-encoded, with no "data:" URL prefix.
    public let data: String
    /// The image's width in pixels, after downsampling to at most 1568px on the long edge.
    public let widthPx: Int
    /// The image's height in pixels, after downsampling to at most 1568px on the long edge.
    public let heightPx: Int

    public init(mediaType: PackingGuidanceImageMediaType, data: String, widthPx: Int, heightPx: Int) {
        self.mediaType = mediaType
        self.data = data
        self.widthPx = widthPx
        self.heightPx = heightPx
    }

    private enum CodingKeys: String, CodingKey {
        case mediaType
        case data
        case widthPx
        case heightPx
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.mediaType = try container.decode(PackingGuidanceImageMediaType.self, forKey: .mediaType)
        self.data = try container.decode(String.self, forKey: .data)
        self.widthPx = try container.decode(Int.self, forKey: .widthPx)
        self.heightPx = try container.decode(Int.self, forKey: .heightPx)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(mediaType, forKey: .mediaType)
        try container.encode(data, forKey: .data)
        try container.encode(widthPx, forKey: .widthPx)
        try container.encode(heightPx, forKey: .heightPx)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.mediaType
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/mediaType")
            }
        }
        do {
            let v0 = self.data
            if v0.count < 1 {
                throw ValidationError(pointer: "/data", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 10000000 {
                throw ValidationError(pointer: "/data", keyword: "maxLength", message: "expected at most 10000000 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9+/]+={0,2}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/data", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9+/]+={0,2}$")
            }
        }
        do {
            let v0 = self.widthPx
            if v0 < 1 {
                throw ValidationError(pointer: "/widthPx", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 1568 {
                throw ValidationError(pointer: "/widthPx", keyword: "maximum", message: "must be <= 1568, got \(v0)")
            }
        }
        do {
            let v0 = self.heightPx
            if v0 < 1 {
                throw ValidationError(pointer: "/heightPx", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 1568 {
                throw ValidationError(pointer: "/heightPx", keyword: "maximum", message: "must be <= 1568, got \(v0)")
            }
        }
    }
}
