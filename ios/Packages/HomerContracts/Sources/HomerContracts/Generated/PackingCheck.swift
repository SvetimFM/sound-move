// GENERATED FILE - do not edit.
// Source: schemas/gateway/PackingCheck.schema.json

import Foundation

/// One deterministic check run on a plan_packing output's boxes: a structural check (a room or item reference that doesn't resolve) or a soft flag (over a weight limit, fragile mixed with heavy, an item too large for any box type - ADR-0009: soft flags, never rejections). The same shape as InventoryCheck, scoped to this task.
public struct PackingCheck: Codable, Hashable, Sendable {
    /// What this check covers (for example "box 'box-1' (medium): weight limit").
    public let description: String
    /// Whether the check passed. A soft flag is always reported as not passed - being flagged at all is the signal; it is shown at review, never a rejection.
    public let passed: Bool
    /// Why the check did not pass. Null when `passed` is true.
    public let reason: String?
    /// The `ref` (or refs, for a cross-box flag) of the PlanBoxAction(s) in PackingPlan.boxes this check is about, so a client resolves it without parsing `description`'s free text.
    public let boxRefs: [String]

    public init(description: String, passed: Bool, reason: String?, boxRefs: [String]) {
        self.description = description
        self.passed = passed
        self.reason = reason
        self.boxRefs = boxRefs
    }

    private enum CodingKeys: String, CodingKey {
        case description
        case passed
        case reason
        case boxRefs
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.description = try container.decode(String.self, forKey: .description)
        self.passed = try container.decode(Bool.self, forKey: .passed)
        self.reason = try container.decodeIfPresent(String.self, forKey: .reason)
        self.boxRefs = try container.decode([String].self, forKey: .boxRefs)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(description, forKey: .description)
        try container.encode(passed, forKey: .passed)
        try container.encode(reason, forKey: .reason)
        try container.encode(boxRefs, forKey: .boxRefs)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.boxRefs
            if v0.count < 1 {
                throw ValidationError(pointer: "/boxRefs", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 2 {
                throw ValidationError(pointer: "/boxRefs", keyword: "maxItems", message: "expected at most 2 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/boxRefs" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 40 {
                        throw ValidationError(pointer: "/boxRefs" + "/\(i1)", keyword: "maxLength", message: "expected at most 40 character(s), got \(v1.count)")
                    }
                }
            }
        }
    }
}
