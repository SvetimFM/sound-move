// GENERATED FILE - do not edit.
// Source: schemas/ai/BoxContentsStepOutput.schema.json

import Foundation

/// Suggested observations, packing advice, questions, notes and a box status for human review.
public struct BoxContentsStepOutput: Codable, Hashable, Sendable {
    /// Only newly visible contents.
    public let recordContents: [BoxObservation]
    /// Short packing instructions.
    public let guides: [String]
    /// Questions with tap options.
    public let questions: [BoxPackingQuestion]
    /// Short memory for the next step.
    public let notes: [String]
    /// Latest visual status for this box.
    public let boxStatus: BoxPackingStatus?

    public init(recordContents: [BoxObservation], guides: [String], questions: [BoxPackingQuestion], notes: [String], boxStatus: BoxPackingStatus?) {
        self.recordContents = recordContents
        self.guides = guides
        self.questions = questions
        self.notes = notes
        self.boxStatus = boxStatus
    }

    private enum CodingKeys: String, CodingKey {
        case recordContents
        case guides
        case questions
        case notes
        case boxStatus
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.recordContents = try container.decode([BoxObservation].self, forKey: .recordContents)
        self.guides = try container.decode([String].self, forKey: .guides)
        self.questions = try container.decode([BoxPackingQuestion].self, forKey: .questions)
        self.notes = try container.decode([String].self, forKey: .notes)
        self.boxStatus = try container.decodeIfPresent(BoxPackingStatus.self, forKey: .boxStatus)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(recordContents, forKey: .recordContents)
        try container.encode(guides, forKey: .guides)
        try container.encode(questions, forKey: .questions)
        try container.encode(notes, forKey: .notes)
        try container.encode(boxStatus, forKey: .boxStatus)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.recordContents
            if v0.count > 40 {
                throw ValidationError(pointer: "/recordContents", keyword: "maxItems", message: "expected at most 40 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/recordContents" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.guides
            if v0.count > 3 {
                throw ValidationError(pointer: "/guides", keyword: "maxItems", message: "expected at most 3 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/guides" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 200 {
                        throw ValidationError(pointer: "/guides" + "/\(i1)", keyword: "maxLength", message: "expected at most 200 character(s), got \(v1.count)")
                    }
                }
            }
        }
        do {
            let v0 = self.questions
            if v0.count > 3 {
                throw ValidationError(pointer: "/questions", keyword: "maxItems", message: "expected at most 3 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/questions" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.notes
            if v0.count > 4 {
                throw ValidationError(pointer: "/notes", keyword: "maxItems", message: "expected at most 4 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/notes" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 200 {
                        throw ValidationError(pointer: "/notes" + "/\(i1)", keyword: "maxLength", message: "expected at most 200 character(s), got \(v1.count)")
                    }
                }
            }
        }
        if let v0 = self.boxStatus {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/boxStatus")
            }
        }
    }
}
