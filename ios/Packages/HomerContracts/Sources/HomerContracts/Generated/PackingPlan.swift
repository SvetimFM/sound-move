// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingPlan.schema.json

import Foundation

/// A tentative plan for the supplied inventory, grouped into boxes, materials, questions and notes. The user can review and edit before creating any boxes. Omitted items remain visible outside the proposed boxes.
public struct PackingPlan: Codable, Hashable, Sendable {
    /// The boxes this plan proposes.
    public let boxes: [PlanBoxAction]
    /// Packing materials this plan recommends, beyond the boxes themselves.
    public let materials: [PackingMaterialsAction]
    /// Questions for the user, with tap options.
    public let questions: [PackingAskUserAction]
    /// Free-text notes about the plan overall.
    public let notes: [PackingNoteAction]

    public init(boxes: [PlanBoxAction], materials: [PackingMaterialsAction], questions: [PackingAskUserAction], notes: [PackingNoteAction]) {
        self.boxes = boxes
        self.materials = materials
        self.questions = questions
        self.notes = notes
    }

    private enum CodingKeys: String, CodingKey {
        case boxes
        case materials
        case questions
        case notes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.boxes = try container.decode([PlanBoxAction].self, forKey: .boxes)
        self.materials = try container.decode([PackingMaterialsAction].self, forKey: .materials)
        self.questions = try container.decode([PackingAskUserAction].self, forKey: .questions)
        self.notes = try container.decode([PackingNoteAction].self, forKey: .notes)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(boxes, forKey: .boxes)
        try container.encode(materials, forKey: .materials)
        try container.encode(questions, forKey: .questions)
        try container.encode(notes, forKey: .notes)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.boxes
            if v0.count > 200 {
                throw ValidationError(pointer: "/boxes", keyword: "maxItems", message: "expected at most 200 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/boxes" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.materials
            if v0.count > 50 {
                throw ValidationError(pointer: "/materials", keyword: "maxItems", message: "expected at most 50 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/materials" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.questions
            if v0.count > 50 {
                throw ValidationError(pointer: "/questions", keyword: "maxItems", message: "expected at most 50 item(s), got \(v0.count)")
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
            if v0.count > 50 {
                throw ValidationError(pointer: "/notes", keyword: "maxItems", message: "expected at most 50 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/notes" + "/\(i1)")
                    }
                }
            }
        }
    }
}
