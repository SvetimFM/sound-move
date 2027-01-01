// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughFrame.schema.json

import Foundation

/// One video keyframe sent to the walkthrough_step task, from the app's own on-device sampling (a scene change or a hold-still, never raw video - video itself is never stored or sent). The app has already downsampled it so the long edge is at most 1568px and converted it to JPEG, the same preparation InventoryFromCaptureImage describes (the provider's vision input does not take HEIC). The gateway re-checks the image's real dimensions against its own frame header and strips metadata before any model call, exactly as it does for inventory_from_capture.
public struct WalkthroughFrame: Codable, Hashable, Sendable {
    /// This frame's 0-based position among the frames sent in this step, 0-3. A WalkthroughAction's `frameIndex` refers back to this number.
    public let index: Int
    /// The frame's encoding. Always "image_jpeg" in this phase.
    public let mediaType: WalkthroughFrameMediaType
    /// The frame's bytes, base64-encoded, with no "data:" URL prefix. Same limits as InventoryFromCaptureImage.data.
    public let data: String
    /// The id of the WalkthroughGuidanceRecord this frame follows up on, when the user acted on a guidance prompt (for example zoomed in after a "zoom in on the bookshelf" prompt). Null when this frame is ordinary continued coverage, not a response to a specific prompt.
    public let respondingToGuidanceId: String?

    public init(index: Int, mediaType: WalkthroughFrameMediaType, data: String, respondingToGuidanceId: String?) {
        self.index = index
        self.mediaType = mediaType
        self.data = data
        self.respondingToGuidanceId = respondingToGuidanceId
    }

    private enum CodingKeys: String, CodingKey {
        case index
        case mediaType
        case data
        case respondingToGuidanceId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.index = try container.decode(Int.self, forKey: .index)
        self.mediaType = try container.decode(WalkthroughFrameMediaType.self, forKey: .mediaType)
        self.data = try container.decode(String.self, forKey: .data)
        self.respondingToGuidanceId = try container.decodeIfPresent(String.self, forKey: .respondingToGuidanceId)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(index, forKey: .index)
        try container.encode(mediaType, forKey: .mediaType)
        try container.encode(data, forKey: .data)
        try container.encode(respondingToGuidanceId, forKey: .respondingToGuidanceId)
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
            if v0 > 3 {
                throw ValidationError(pointer: "/index", keyword: "maximum", message: "must be <= 3, got \(v0)")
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
        if let v0 = self.respondingToGuidanceId {
            if v0.count < 1 {
                throw ValidationError(pointer: "/respondingToGuidanceId", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/respondingToGuidanceId", keyword: "maxLength", message: "expected at most 64 character(s), got \(v0.count)")
            }
        }
    }
}
