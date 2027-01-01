// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceMaterialsAction.schema.json

import Foundation

/// A packing material this item needs, with how much and why. Quantities are always a range (CLAUDE.md invariant 7) - an exact count is never known until packing is underway.
public struct GuidanceMaterialsAction: Codable, Hashable, Sendable {
    /// Discriminator; always "materials".
    public let type: String
    /// The material's name (for example "Medium boxes", "Bubble wrap", "Packing paper", "Furniture blankets").
    public let name: String
    /// How much of this material this item is likely to need.
    public let quantity: QuantityRange
    /// Why this item needs this material, in plain words.
    public let reason: String

    public init(type: String, name: String, quantity: QuantityRange, reason: String) {
        self.type = type
        self.name = name
        self.quantity = quantity
        self.reason = reason
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case name
        case quantity
        case reason
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.name = try container.decode(String.self, forKey: .name)
        self.quantity = try container.decode(QuantityRange.self, forKey: .quantity)
        self.reason = try container.decode(String.self, forKey: .reason)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(name, forKey: .name)
        try container.encode(quantity, forKey: .quantity)
        try container.encode(reason, forKey: .reason)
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
            let v0 = self.reason
            if v0.count < 1 {
                throw ValidationError(pointer: "/reason", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 200 {
                throw ValidationError(pointer: "/reason", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
    }
}
