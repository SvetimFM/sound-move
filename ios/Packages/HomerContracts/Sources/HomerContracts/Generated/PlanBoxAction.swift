// GENERATED FILE - do not edit.
// Source: schemas/ai/PlanBoxAction.schema.json

import Foundation

/// One box the model proposes packing - a planned box, not yet created. Nothing commits from this: the app holds it as an editable draft until the user taps "Create these boxes", which maps it to a real box.added event (ADR-0009: the model leads, the harness equips). One of PackingPlan's four parallel action lists, not a discriminated union member - packages/ai's structured-output bundler rejects `oneOf` for any model-facing schema, so the plan's actions are split by kind into separate arrays instead of one interleaved, type-tagged list.
public struct PlanBoxAction: Codable, Hashable, Sendable {
    /// A short id this plan uses to refer to this box from an ask_user or note action (for example "box-1"). Scoped to this response only - never a real box id.
    public let ref: String
    /// The 0-based position, in PlanPackingInput.rooms, of the room this box is packed from.
    public let roomIndex: Int
    /// The kind of box to use, from the reference hints given in context.
    public let boxType: PlanBoxActionBoxType
    /// Ids of already-committed items (from this room's PackingInventoryItem list) going in this box.
    public let itemRefs: [UUID]
    /// Short descriptions of contents that are not a tracked item (for example "kitchen utensils" or "loose cables").
    public let looseDescriptions: [String]
    /// This box's estimated packed weight.
    public let estimatedWeight: WeightRange
    /// True when this box holds fragile contents and should be flagged for careful handling.
    public let fragile: Bool
    /// A short packing note for this box (for example "wrap glasses individually"). Null when there is nothing notable to add.
    public let packingNotes: String?

    public init(ref: String, roomIndex: Int, boxType: PlanBoxActionBoxType, itemRefs: [UUID], looseDescriptions: [String], estimatedWeight: WeightRange, fragile: Bool, packingNotes: String?) {
        self.ref = ref
        self.roomIndex = roomIndex
        self.boxType = boxType
        self.itemRefs = itemRefs
        self.looseDescriptions = looseDescriptions
        self.estimatedWeight = estimatedWeight
        self.fragile = fragile
        self.packingNotes = packingNotes
    }

    private enum CodingKeys: String, CodingKey {
        case ref
        case roomIndex
        case boxType
        case itemRefs
        case looseDescriptions
        case estimatedWeight
        case fragile
        case packingNotes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.ref = try container.decode(String.self, forKey: .ref)
        self.roomIndex = try container.decode(Int.self, forKey: .roomIndex)
        self.boxType = try container.decode(PlanBoxActionBoxType.self, forKey: .boxType)
        self.itemRefs = try container.decode([UUID].self, forKey: .itemRefs)
        self.looseDescriptions = try container.decode([String].self, forKey: .looseDescriptions)
        self.estimatedWeight = try container.decode(WeightRange.self, forKey: .estimatedWeight)
        self.fragile = try container.decode(Bool.self, forKey: .fragile)
        self.packingNotes = try container.decodeIfPresent(String.self, forKey: .packingNotes)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ref, forKey: .ref)
        try container.encode(roomIndex, forKey: .roomIndex)
        try container.encode(boxType, forKey: .boxType)
        try container.encode(itemRefs.map { value0 in value0.uuidString.lowercased() }, forKey: .itemRefs)
        try container.encode(looseDescriptions, forKey: .looseDescriptions)
        try container.encode(estimatedWeight, forKey: .estimatedWeight)
        try container.encode(fragile, forKey: .fragile)
        try container.encode(packingNotes, forKey: .packingNotes)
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
            if v0.count > 40 {
                throw ValidationError(pointer: "/ref", keyword: "maxLength", message: "expected at most 40 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.roomIndex
            if v0 < 0 {
                throw ValidationError(pointer: "/roomIndex", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 63 {
                throw ValidationError(pointer: "/roomIndex", keyword: "maximum", message: "must be <= 63, got \(v0)")
            }
        }
        do {
            let v0 = self.boxType
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/boxType")
            }
        }
        do {
            let v0 = self.itemRefs
            if v0.count > 500 {
                throw ValidationError(pointer: "/itemRefs", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.looseDescriptions
            if v0.count > 50 {
                throw ValidationError(pointer: "/looseDescriptions", keyword: "maxItems", message: "expected at most 50 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/looseDescriptions" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 200 {
                        throw ValidationError(pointer: "/looseDescriptions" + "/\(i1)", keyword: "maxLength", message: "expected at most 200 character(s), got \(v1.count)")
                    }
                }
            }
        }
        do {
            let v0 = self.estimatedWeight
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/estimatedWeight")
            }
        }
        if let v0 = self.packingNotes {
            if v0.count > 500 {
                throw ValidationError(pointer: "/packingNotes", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
    }
}
