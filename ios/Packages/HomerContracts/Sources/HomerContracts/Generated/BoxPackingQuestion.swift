// GENERATED FILE - do not edit.
// Source: schemas/ai/BoxPackingQuestion.schema.json

import Foundation

/// A short question to resolve uncertainty about the selected box.
public struct BoxPackingQuestion: Codable, Hashable, Sendable {
    /// Ask about packing or the visible contents.
    public let question: String
    /// Short choices.
    public let options: [String]

    public init(question: String, options: [String]) {
        self.question = question
        self.options = options
    }

    private enum CodingKeys: String, CodingKey {
        case question
        case options
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.question = try container.decode(String.self, forKey: .question)
        self.options = try container.decode([String].self, forKey: .options)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(question, forKey: .question)
        try container.encode(options, forKey: .options)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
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
            if v0.count < 2 {
                throw ValidationError(pointer: "/options", keyword: "minItems", message: "expected at least 2 item(s), got \(v0.count)")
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
                    if v1.count > 64 {
                        throw ValidationError(pointer: "/options" + "/\(i1)", keyword: "maxLength", message: "expected at most 64 character(s), got \(v1.count)")
                    }
                }
            }
        }
    }
}
