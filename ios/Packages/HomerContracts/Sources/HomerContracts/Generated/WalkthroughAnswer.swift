// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughAnswer.schema.json

import Foundation

/// The user's answer to an earlier `ask_user` action in this session, sent back so the model has it as context (for example "Is this cabinet coming with you?" -> "No").
public struct WalkthroughAnswer: Codable, Hashable, Sendable {
    /// The id of the WalkthroughAskUserAction this answers.
    public let questionId: String
    /// The question as originally asked, so the model does not need to look it up elsewhere.
    public let question: String
    /// What the user answered - the tapped option's text, or a short free-form reply.
    public let answer: String

    public init(questionId: String, question: String, answer: String) {
        self.questionId = questionId
        self.question = question
        self.answer = answer
    }

    private enum CodingKeys: String, CodingKey {
        case questionId
        case question
        case answer
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.questionId = try container.decode(String.self, forKey: .questionId)
        self.question = try container.decode(String.self, forKey: .question)
        self.answer = try container.decode(String.self, forKey: .answer)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(questionId, forKey: .questionId)
        try container.encode(question, forKey: .question)
        try container.encode(answer, forKey: .answer)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.questionId
            if v0.count < 1 {
                throw ValidationError(pointer: "/questionId", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/questionId", keyword: "maxLength", message: "expected at most 64 character(s), got \(v0.count)")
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
            let v0 = self.answer
            if v0.count < 1 {
                throw ValidationError(pointer: "/answer", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 120 {
                throw ValidationError(pointer: "/answer", keyword: "maxLength", message: "expected at most 120 character(s), got \(v0.count)")
            }
        }
    }
}
