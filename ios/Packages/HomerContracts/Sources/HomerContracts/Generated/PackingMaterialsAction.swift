// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingMaterialsAction.schema.json

import Foundation

/// A packing material the plan recommends buying or gathering (for example packing paper or bubble wrap), beyond the boxes themselves. One of PackingPlan's four parallel action lists (see PlanBoxAction's doc comment for why there is no discriminated union).
public struct PackingMaterialsAction: Codable, Hashable, Sendable {
    /// The material's name (for example "Packing paper" or "Bubble wrap").
    public let name: String
    /// How much of it to get, as a range.
    public let quantity: CountRange
    /// A short reason this material is recommended (for example "for the dish pack's glassware").
    public let why: String

    public init(name: String, quantity: CountRange, why: String) {
        self.name = name
        self.quantity = quantity
        self.why = why
    }

    private enum CodingKeys: String, CodingKey {
        case name
        case quantity
        case why
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try container.decode(String.self, forKey: .name)
        self.quantity = try container.decode(CountRange.self, forKey: .quantity)
        self.why = try container.decode(String.self, forKey: .why)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(quantity, forKey: .quantity)
        try container.encode(why, forKey: .why)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.name
            if v0.count < 1 {
                throw ValidationError(pointer: "/name", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 100 {
                throw ValidationError(pointer: "/name", keyword: "maxLength", message: "expected at most 100 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.quantity
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/quantity")
            }
        }
        do {
            let v0 = self.why
            if v0.count < 1 {
                throw ValidationError(pointer: "/why", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 300 {
                throw ValidationError(pointer: "/why", keyword: "maxLength", message: "expected at most 300 character(s), got \(v0.count)")
            }
        }
    }
}
