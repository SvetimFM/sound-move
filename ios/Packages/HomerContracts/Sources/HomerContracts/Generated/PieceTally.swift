// GENERATED FILE - do not edit.
// Source: schemas/common/PieceTally.schema.json

import Foundation

/// Resident's current count on one inventory line. Damage is part of the present count. Missing and unchecked belongings are distinct.
public struct PieceTally: Codable, Hashable, Sendable {
    /// Number of pieces in the reviewed group.
    public let expected: Int
    /// Pieces physically loaded at pickup or received at delivery, including damaged pieces.
    public let present: Int
    /// Of the pieces present at delivery, how many have damage. Always zero at pickup.
    public let damaged: Int
    /// Pieces specifically reported missing at delivery. Always zero at pickup.
    public let missing: Int

    public init(expected: Int, present: Int, damaged: Int, missing: Int) {
        self.expected = expected
        self.present = present
        self.damaged = damaged
        self.missing = missing
    }

    private enum CodingKeys: String, CodingKey {
        case expected
        case present
        case damaged
        case missing
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.expected = try container.decode(Int.self, forKey: .expected)
        self.present = try container.decode(Int.self, forKey: .present)
        self.damaged = try container.decode(Int.self, forKey: .damaged)
        self.missing = try container.decode(Int.self, forKey: .missing)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(expected, forKey: .expected)
        try container.encode(present, forKey: .present)
        try container.encode(damaged, forKey: .damaged)
        try container.encode(missing, forKey: .missing)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.expected
            if v0 < 1 {
                throw ValidationError(pointer: "/expected", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 500 {
                throw ValidationError(pointer: "/expected", keyword: "maximum", message: "must be <= 500, got \(v0)")
            }
        }
        do {
            let v0 = self.present
            if v0 < 0 {
                throw ValidationError(pointer: "/present", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 500 {
                throw ValidationError(pointer: "/present", keyword: "maximum", message: "must be <= 500, got \(v0)")
            }
        }
        do {
            let v0 = self.damaged
            if v0 < 0 {
                throw ValidationError(pointer: "/damaged", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 500 {
                throw ValidationError(pointer: "/damaged", keyword: "maximum", message: "must be <= 500, got \(v0)")
            }
        }
        do {
            let v0 = self.missing
            if v0 < 0 {
                throw ValidationError(pointer: "/missing", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 500 {
                throw ValidationError(pointer: "/missing", keyword: "maximum", message: "must be <= 500, got \(v0)")
            }
        }
    }
}
