// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceAskUserAction.schema.json

import Foundation

/// A question only the user can answer about this item (for example "Pack the good china separately from everyday dishes?"), shown as tap options rather than a text box (invariant 6: UI, not chat). Ask only when the answer actually changes the guidance - not idle chatter.
public struct GuidanceAskUserAction: Codable, Hashable, Sendable {
    /// Discriminator; always "ask_user".
    public let type: String
    /// This question's id, assigned by the model.
    public let id: String
    /// The question, in plain words.
    public let question: String
    /// Tap options for the user to choose from, 0 to 5 of them. Empty when the question is better answered freely than from a short list.
    public let options: [String]

    public init(type: String, id: String, question: String, options: [String]) {
        self.type = type
        self.id = id
        self.question = question
        self.options = options
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case id
        case question
        case options
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.id = try container.decode(String.self, forKey: .id)
        self.question = try container.decode(String.self, forKey: .question)
        self.options = try container.decode([String].self, forKey: .options)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(id, forKey: .id)
        try container.encode(question, forKey: .question)
        try container.encode(options, forKey: .options)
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
        }
        do {
            let v0 = self.question
            if v0.count < 1 {
                throw ValidationError(pointer: "/question", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 200 {
                throw ValidationError(pointer: "/question", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.options
            if v0.count < 0 {
                throw ValidationError(pointer: "/options", keyword: "minItems", message: "expected at least 0 item(s), got \(v0.count)")
            }
            if v0.count > 5 {
                throw ValidationError(pointer: "/options", keyword: "maxItems", message: "expected at most 5 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/options" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 40 {
                        throw ValidationError(pointer: "/options" + "/\(i1)", keyword: "maxLength", message: "expected at most 40 character(s), got \(v1.count)")
                    }
                }
            }
        }
    }
}
