// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughStepOutput.schema.json

import Foundation

/// The output of one step of the walkthrough_step task: the actions the model chooses to take this step, in no particular order. The harness checks structure and safety only (schema, that frame/box references resolve, that an inferred item gives a reason, class E redaction) and never judgment - plausibility outliers become soft flags shown at review, not drops (ADR-0009).
public struct WalkthroughStepOutput: Codable, Hashable, Sendable {
    /// The actions this step is taking, up to 40 of them.
    public let actions: [WalkthroughAction]

    public init(actions: [WalkthroughAction]) {
        self.actions = actions
    }

    private enum CodingKeys: String, CodingKey {
        case actions
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.actions = try container.decode([WalkthroughAction].self, forKey: .actions)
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
            if v0.count > 40 {
                throw ValidationError(pointer: "/actions", keyword: "maxItems", message: "expected at most 40 item(s), got \(v0.count)")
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
