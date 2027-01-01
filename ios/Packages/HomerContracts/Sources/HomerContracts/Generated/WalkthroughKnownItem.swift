// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughKnownItem.schema.json

import Foundation

/// One item already known in this room's session, as context for walkthrough_step: something proposed in an earlier step, confirmed or corrected by the user, or measured by RoomPlan. Sent back on every step so the model does not repeat what it has already found - it never needs to be re-identified, only refined (via WalkthroughProposeItemAction.refines) if a later frame reveals a better count or a correction.
public struct WalkthroughKnownItem: Codable, Hashable, Sendable {
    /// The item's stable id within this session, assigned by the model when it first proposed the item (or by the app, for something RoomPlan measured before the walkthrough started).
    public let ref: String
    /// A short, generic description of the item or item group (for example "Blue sofa" or "Moving boxes, medium").
    public let label: String
    /// The item's broad category.
    public let category: ItemCategory
    /// How many of this item this entry represents. Capped well above any real household quantity, the same bound InventoryCandidateItem.quantity uses.
    public let quantity: Int
    /// Where this item stands in the household review flow: "proposed" (not yet reviewed by the user), "confirmed" (the user accepted it), "measured" (RoomPlan measured it directly), or "rejected" (the user declined it - still sent back so the model does not propose it again).
    public let status: WalkthroughKnownItemStatus

    public init(ref: String, label: String, category: ItemCategory, quantity: Int, status: WalkthroughKnownItemStatus) {
        self.ref = ref
        self.label = label
        self.category = category
        self.quantity = quantity
        self.status = status
    }

    private enum CodingKeys: String, CodingKey {
        case ref
        case label
        case category
        case quantity
        case status
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.ref = try container.decode(String.self, forKey: .ref)
        self.label = try container.decode(String.self, forKey: .label)
        self.category = try container.decode(ItemCategory.self, forKey: .category)
        self.quantity = try container.decode(Int.self, forKey: .quantity)
        self.status = try container.decode(WalkthroughKnownItemStatus.self, forKey: .status)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ref, forKey: .ref)
        try container.encode(label, forKey: .label)
        try container.encode(category, forKey: .category)
        try container.encode(quantity, forKey: .quantity)
        try container.encode(status, forKey: .status)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.ref
            if v0.count < 1 {
                throw ValidationError(pointer: "/ref", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/ref", keyword: "maxLength", message: "expected at most 64 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.label
            if v0.count < 1 {
                throw ValidationError(pointer: "/label", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 120 {
                throw ValidationError(pointer: "/label", keyword: "maxLength", message: "expected at most 120 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.category
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/category")
            }
        }
        do {
            let v0 = self.quantity
            if v0 < 1 {
                throw ValidationError(pointer: "/quantity", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 500 {
                throw ValidationError(pointer: "/quantity", keyword: "maximum", message: "must be <= 500, got \(v0)")
            }
        }
        do {
            let v0 = self.status
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/status")
            }
        }
    }
}
