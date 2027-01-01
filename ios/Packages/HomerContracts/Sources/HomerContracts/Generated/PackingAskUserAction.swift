// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingAskUserAction.schema.json

import Foundation

/// A question the model wants the user to answer before or while reviewing the plan, with tap options (ADR-0009's ask_user vocabulary - a voice without a text box, never a free-text chat). One of PackingPlan's four parallel action lists (see PlanBoxAction's doc comment for why there is no discriminated union).
public struct PackingAskUserAction: Codable, Hashable, Sendable {
    /// The question, in plain words (for example "Should the patio plants travel with you or stay?").
    public let question: String
    /// Tap options for the user to choose from.
    public let options: [String]
    /// The `ref` of the PlanBoxAction this question is about, when it's about one specific planned box. Null when the question is general.
    public let relatedBoxRef: String?

    public init(question: String, options: [String], relatedBoxRef: String?) {
        self.question = question
        self.options = options
        self.relatedBoxRef = relatedBoxRef
    }

    private enum CodingKeys: String, CodingKey {
        case question
        case options
        case relatedBoxRef
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.question = try container.decode(String.self, forKey: .question)
        self.options = try container.decode([String].self, forKey: .options)
        self.relatedBoxRef = try container.decodeIfPresent(String.self, forKey: .relatedBoxRef)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(question, forKey: .question)
        try container.encode(options, forKey: .options)
        try container.encode(relatedBoxRef, forKey: .relatedBoxRef)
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
            if v0.count > 300 {
                throw ValidationError(pointer: "/question", keyword: "maxLength", message: "expected at most 300 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.options
            if v0.count < 1 {
                throw ValidationError(pointer: "/options", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 6 {
                throw ValidationError(pointer: "/options", keyword: "maxItems", message: "expected at most 6 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/options" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 100 {
                        throw ValidationError(pointer: "/options" + "/\(i1)", keyword: "maxLength", message: "expected at most 100 character(s), got \(v1.count)")
                    }
                }
            }
        }
        if let v0 = self.relatedBoxRef {
            if v0.count > 40 {
                throw ValidationError(pointer: "/relatedBoxRef", keyword: "maxLength", message: "expected at most 40 character(s), got \(v0.count)")
            }
        }
    }
}
