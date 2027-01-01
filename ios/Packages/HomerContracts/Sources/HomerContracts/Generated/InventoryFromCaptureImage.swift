// GENERATED FILE - do not edit.
// Source: schemas/ai/InventoryFromCaptureImage.schema.json

import Foundation

/// One room photo sent to the inventory_from_capture task. The app has already downsampled it so the long edge is at most 1568px (Homer's own cap, not necessarily the provider's own resize threshold - sending anything larger only costs more tokens with no quality benefit) and converted it to JPEG (the provider's vision input does not take HEIC). The gateway re-checks the image's real dimensions against its own frame header, not just this declared widthPx/heightPx.
public struct InventoryFromCaptureImage: Codable, Hashable, Sendable {
    /// This image's 0-based position among the images sent in this request. A candidate item's `seenInImageIndex` refers back to this number, so it must match the image's actual position in `InventoryFromCaptureInput.images`.
    public let index: Int
    /// The image's encoding. Always "image_jpeg" in this phase: the app converts any HEIC source before sending, since the provider's vision input does not accept HEIC.
    public let mediaType: InventoryFromCaptureImageMediaType
    /// The image bytes, base64-encoded, with no "data:" URL prefix.
    public let data: String
    /// The image's width in pixels, after downsampling to at most 1568px on the long edge.
    public let widthPx: Int
    /// The image's height in pixels, after downsampling to at most 1568px on the long edge.
    public let heightPx: Int

    public init(index: Int, mediaType: InventoryFromCaptureImageMediaType, data: String, widthPx: Int, heightPx: Int) {
        self.index = index
        self.mediaType = mediaType
        self.data = data
        self.widthPx = widthPx
        self.heightPx = heightPx
    }

    private enum CodingKeys: String, CodingKey {
        case index
        case mediaType
        case data
        case widthPx
        case heightPx
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.index = try container.decode(Int.self, forKey: .index)
        self.mediaType = try container.decode(InventoryFromCaptureImageMediaType.self, forKey: .mediaType)
        self.data = try container.decode(String.self, forKey: .data)
        self.widthPx = try container.decode(Int.self, forKey: .widthPx)
        self.heightPx = try container.decode(Int.self, forKey: .heightPx)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(index, forKey: .index)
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
            let v0 = self.index
            if v0 < 0 {
                throw ValidationError(pointer: "/index", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 9 {
                throw ValidationError(pointer: "/index", keyword: "maximum", message: "must be <= 9, got \(v0)")
            }
        }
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
