// GENERATED FILE - do not edit.
// Source: schemas/gateway/InventoryCheck.schema.json

import Foundation

/// One deterministic check run on an inventory_from_capture candidate item: a structural check (range ordering, a bounding box or image index), a plausibility check against category priors, or a likely-duplicate flag. `description` names which item and which check; `reason` explains a failure. The same shape as DateCheck, scoped to this task so a client does not have to read an unrelated task's check as this one's.
public struct InventoryCheck: Codable, Hashable, Sendable {
    /// What this check covers (for example "item 2 ('Blue sofa'): weight range").
    public let description: String
    /// Whether the check passed. A likely-duplicate flag is always reported as not passed - being flagged at all is the signal.
    public let passed: Bool
    /// Why the check did not pass. Null when `passed` is true.
    public let reason: String?
    /// Fix round 1 item 4: the index (or indices, for a duplicate-flag pair) into InventoryCandidates.items this check is actually about, structured rather than embedded only in `description`'s free text. One entry for a structural or plausibility check; exactly two (in the order they appear in `description`) for a duplicate flag. A client resolves a check back to the item(s) it concerns by reading this field, not by parsing `description` - a model-derived item label can itself contain text that looks like another check's description (for example the literal substring " and item 7"), which made free-text parsing unreliable.
    public let itemIndices: [Int]

    public init(description: String, passed: Bool, reason: String?, itemIndices: [Int]) {
        self.description = description
        self.passed = passed
        self.reason = reason
        self.itemIndices = itemIndices
    }

    private enum CodingKeys: String, CodingKey {
        case description
        case passed
        case reason
        case itemIndices
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.description = try container.decode(String.self, forKey: .description)
        self.passed = try container.decode(Bool.self, forKey: .passed)
        self.reason = try container.decodeIfPresent(String.self, forKey: .reason)
        self.itemIndices = try container.decode([Int].self, forKey: .itemIndices)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(description, forKey: .description)
        try container.encode(passed, forKey: .passed)
        try container.encode(reason, forKey: .reason)
        try container.encode(itemIndices, forKey: .itemIndices)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.itemIndices
            if v0.count < 1 {
                throw ValidationError(pointer: "/itemIndices", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 2 {
                throw ValidationError(pointer: "/itemIndices", keyword: "maxItems", message: "expected at most 2 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1 < 0 {
                        throw ValidationError(pointer: "/itemIndices" + "/\(i1)", keyword: "minimum", message: "must be >= 0, got \(v1)")
                    }
                }
            }
        }
    }
}
