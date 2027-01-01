// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughGuideAction.schema.json

import Foundation

/// A prompt telling the user where and why to look next (for example "Zoom in on the bookshelf: I can see books but can't count them"). Check `guidanceHistory` first - never repeat the same `kind` and `target` once an earlier record shows it as "done" or "skipped".
public struct WalkthroughGuideAction: Codable, Hashable, Sendable {
    /// Discriminator; always "guide".
    public let type: String
    /// This prompt's id, assigned by the model. The app echoes it back in guidanceHistory and in any frame's `respondingToGuidanceId`.
    public let id: String
    /// What kind of look or adjustment this prompt is asking for.
    public let kind: WalkthroughGuidanceKind
    /// What to look at, in plain words (for example "the bookshelf").
    public let target: String
    /// Why, in plain words the user will see (for example "I can see books but can't count them").
    public let reason: String
    /// The `index` of the frame (from this step's `frames`) this prompt is pointing at, when there is one. Null when the prompt is not tied to a specific frame.
    public let frameIndex: Int?
    /// Where in that frame the prompt is pointing. Null when no specific box applies.
    public let boundingBox: BoundingBox?
    /// How urgent this prompt is relative to any others this step - "high" for something likely to matter a lot (a large closet, a probable high-value item), "low" for a minor nicety.
    public let priority: WalkthroughGuideActionPriority

    public init(type: String, id: String, kind: WalkthroughGuidanceKind, target: String, reason: String, frameIndex: Int?, boundingBox: BoundingBox?, priority: WalkthroughGuideActionPriority) {
        self.type = type
        self.id = id
        self.kind = kind
        self.target = target
        self.reason = reason
        self.frameIndex = frameIndex
        self.boundingBox = boundingBox
        self.priority = priority
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case id
        case kind
        case target
        case reason
        case frameIndex
        case boundingBox
        case priority
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.id = try container.decode(String.self, forKey: .id)
        self.kind = try container.decode(WalkthroughGuidanceKind.self, forKey: .kind)
        self.target = try container.decode(String.self, forKey: .target)
        self.reason = try container.decode(String.self, forKey: .reason)
        self.frameIndex = try container.decodeIfPresent(Int.self, forKey: .frameIndex)
        self.boundingBox = try container.decodeIfPresent(BoundingBox.self, forKey: .boundingBox)
        self.priority = try container.decode(WalkthroughGuideActionPriority.self, forKey: .priority)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(id, forKey: .id)
        try container.encode(kind, forKey: .kind)
        try container.encode(target, forKey: .target)
        try container.encode(reason, forKey: .reason)
        try container.encode(frameIndex, forKey: .frameIndex)
        try container.encode(boundingBox, forKey: .boundingBox)
        try container.encode(priority, forKey: .priority)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.id
            if v0.count < 1 {
                throw ValidationError(pointer: "/id", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/id", keyword: "maxLength", message: "expected at most 64 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9_-]{1,64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/id", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9_-]{1,64}$")
            }
        }
        do {
            let v0 = self.kind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
        do {
            let v0 = self.target
            if v0.count < 1 {
                throw ValidationError(pointer: "/target", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 120 {
                throw ValidationError(pointer: "/target", keyword: "maxLength", message: "expected at most 120 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.reason
            if v0.count < 1 {
                throw ValidationError(pointer: "/reason", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 200 {
                throw ValidationError(pointer: "/reason", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.frameIndex {
            if v0 < 0 {
                throw ValidationError(pointer: "/frameIndex", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 3 {
                throw ValidationError(pointer: "/frameIndex", keyword: "maximum", message: "must be <= 3, got \(v0)")
            }
        }
        if let v0 = self.boundingBox {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/boundingBox")
            }
        }
        do {
            let v0 = self.priority
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/priority")
            }
        }
    }
}
