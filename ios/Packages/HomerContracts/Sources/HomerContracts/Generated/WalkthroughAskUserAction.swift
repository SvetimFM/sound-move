// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughAskUserAction.schema.json

import Foundation

/// A question only the user can answer (for example "Is this cabinet coming with you?"), shown as tap options rather than a text box (invariant 6: UI, not chat). Ask only when the answer actually changes what happens next - not idle chatter.
public struct WalkthroughAskUserAction: Codable, Hashable, Sendable {
    /// Discriminator; always "ask_user".
    public let type: String
    /// This question's id, assigned by the model. The app echoes it back in a WalkthroughAnswer's `questionId` once answered.
    public let id: String
    /// The question, in plain words.
    public let question: String
    /// Tap options for the user to choose from, 0 to 5 of them. Empty when the question is better answered freely than from a short list.
    public let options: [String]
    /// The `ref` of the item (from `knownItems`, or proposed earlier this step) this question is about, when there is one. Null when the question is about the room generally.
    public let aboutRef: String?

    public init(type: String, id: String, question: String, options: [String], aboutRef: String?) {
        self.type = type
        self.id = id
        self.question = question
        self.options = options
        self.aboutRef = aboutRef
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case id
        case question
        case options
        case aboutRef
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.id = try container.decode(String.self, forKey: .id)
        self.question = try container.decode(String.self, forKey: .question)
        self.options = try container.decode([String].self, forKey: .options)
        self.aboutRef = try container.decodeIfPresent(String.self, forKey: .aboutRef)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(id, forKey: .id)
        try container.encode(question, forKey: .question)
        try container.encode(options, forKey: .options)
        try container.encode(aboutRef, forKey: .aboutRef)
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
        if let v0 = self.aboutRef {
            if v0.count < 1 {
                throw ValidationError(pointer: "/aboutRef", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/aboutRef", keyword: "maxLength", message: "expected at most 64 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9_-]{1,64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/aboutRef", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9_-]{1,64}$")
            }
        }
    }
}
