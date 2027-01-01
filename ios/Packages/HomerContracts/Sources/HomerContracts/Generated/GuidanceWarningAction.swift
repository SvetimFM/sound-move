// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceWarningAction.schema.json

import Foundation

/// A short, important caution about this item - for example a hazard movers won't transport, or how to keep it safe ("Keep the TV upright", "Movers won't take propane tanks"). Plain words; never legal or insurance advice (CLAUDE.md invariant 9).
public struct GuidanceWarningAction: Codable, Hashable, Sendable {
    /// Discriminator; always "warning".
    public let type: String
    /// The warning, in plain words.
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
            if v0.count > 200 {
                throw ValidationError(pointer: "/text", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
    }
}
