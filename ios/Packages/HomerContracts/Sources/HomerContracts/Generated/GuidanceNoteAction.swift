// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceNoteAction.schema.json

import Foundation

/// A short aside about this item that doesn't fit the other card types (for example "this set has pieces already wrapped") - never legal or insurance advice, and never a substitute for a warning the user needs to see prominently.
public struct GuidanceNoteAction: Codable, Hashable, Sendable {
    /// Discriminator; always "note".
    public let type: String
    /// The note's text.
    public let text: String

    public init(type: String, text: String) {
        self.type = type
        self.text = text
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case text
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.text = try container.decode(String.self, forKey: .text)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(text, forKey: .text)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.text
            if v0.count < 1 {
                throw ValidationError(pointer: "/text", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 280 {
                throw ValidationError(pointer: "/text", keyword: "maxLength", message: "expected at most 280 character(s), got \(v0.count)")
            }
        }
    }
}
