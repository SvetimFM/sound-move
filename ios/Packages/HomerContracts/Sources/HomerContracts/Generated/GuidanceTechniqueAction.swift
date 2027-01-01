// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceTechniqueAction.schema.json

import Foundation

/// Ordered, concrete packing steps for this item - for example how to box a mirror or wrap a lamp shade - grounded in the item's own facts (its material, size and fragility), not a generic packing tip.
public struct GuidanceTechniqueAction: Codable, Hashable, Sendable {
    /// Discriminator; always "technique".
    public let type: String
    /// The packing steps, in the order to do them. At most 8 steps, each a short, actionable instruction.
    public let steps: [String]

    public init(type: String, steps: [String]) {
        self.type = type
        self.steps = steps
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case steps
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.steps = try container.decode([String].self, forKey: .steps)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(steps, forKey: .steps)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.steps
            if v0.count < 1 {
                throw ValidationError(pointer: "/steps", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 8 {
                throw ValidationError(pointer: "/steps", keyword: "maxItems", message: "expected at most 8 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/steps" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 200 {
                        throw ValidationError(pointer: "/steps" + "/\(i1)", keyword: "maxLength", message: "expected at most 200 character(s), got \(v1.count)")
                    }
                }
            }
        }
    }
}
