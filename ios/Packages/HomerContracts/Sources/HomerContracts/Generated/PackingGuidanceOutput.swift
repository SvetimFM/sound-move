// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingGuidanceOutput.schema.json

import Foundation

/// The packing_guidance task's output: the cards this item's guidance is made of. At least one card - even an item with nothing special about it gets a short note saying so, rather than an empty response.
public struct PackingGuidanceOutput: Codable, Hashable, Sendable {
    /// The guidance cards, in the order they should be shown.
    public let actions: [GuidanceCard]

    public init(actions: [GuidanceCard]) {
        self.actions = actions
    }

    private enum CodingKeys: String, CodingKey {
        case actions
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.actions = try container.decode([GuidanceCard].self, forKey: .actions)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(actions, forKey: .actions)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.actions
            if v0.count < 1 {
                throw ValidationError(pointer: "/actions", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 20 {
                throw ValidationError(pointer: "/actions", keyword: "maxItems", message: "expected at most 20 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/actions" + "/\(i1)")
                    }
                }
            }
        }
    }
}
