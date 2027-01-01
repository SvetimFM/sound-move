// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughNoteAction.schema.json

import Foundation

/// A short note the model wants back verbatim next step, as its own memory (for example "user said the blue armchair is not coming"). Never shown to the user directly - use `ask_user` or `guide` for anything that needs to reach them.
public struct WalkthroughNoteAction: Codable, Hashable, Sendable {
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
