// GENERATED FILE - do not edit.
// Source: schemas/gateway/WalkthroughCheck.schema.json

import Foundation

/// One deterministic check run on a walkthrough_step action: either a hard structural check that caused the action to be rejected (removed from the response's `output.actions`), or a soft plausibility flag attached to an action that was kept. The same generic shape InventoryCheck and DateCheck already use, scoped to this task.
public struct WalkthroughCheck: Codable, Hashable, Sendable {
    /// What this check covers (for example "action 2 ('Blue sofa' propose_item): plausibility").
    public let description: String
    /// Whether the check passed. Always false for an entry in `rejectedActions` (failing is why the action was removed) and for a likely-duplicate-style flag - being flagged at all is the signal.
    public let passed: Bool
    /// Why the check did not pass. Null when `passed` is true.
    public let reason: String?
    /// The index (or indices) into the model's own action list this check is about. For `rejectedActions`, this indexes the model's raw, unfiltered action list (the action itself is no longer in the response's `output.actions`, since it was removed) - diagnostic only. For `flags`, this indexes the *returned* `output.actions`, so the app can resolve it directly.
    public let actionIndices: [Int]

    public init(description: String, passed: Bool, reason: String?, actionIndices: [Int]) {
        self.description = description
        self.passed = passed
        self.reason = reason
        self.actionIndices = actionIndices
    }

    private enum CodingKeys: String, CodingKey {
        case description
        case passed
        case reason
        case actionIndices
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.description = try container.decode(String.self, forKey: .description)
        self.passed = try container.decode(Bool.self, forKey: .passed)
        self.reason = try container.decodeIfPresent(String.self, forKey: .reason)
        self.actionIndices = try container.decode([Int].self, forKey: .actionIndices)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(description, forKey: .description)
        try container.encode(passed, forKey: .passed)
        try container.encode(reason, forKey: .reason)
        try container.encode(actionIndices, forKey: .actionIndices)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.actionIndices
            if v0.count < 1 {
                throw ValidationError(pointer: "/actionIndices", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 2 {
                throw ValidationError(pointer: "/actionIndices", keyword: "maxItems", message: "expected at most 2 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1 < 0 {
                        throw ValidationError(pointer: "/actionIndices" + "/\(i1)", keyword: "minimum", message: "must be >= 0, got \(v1)")
                    }
                }
            }
        }
    }
}
