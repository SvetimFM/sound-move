// GENERATED FILE - do not edit.
// Source: schemas/common/Constrained.schema.json

import Foundation
import HomerContracts

/// Test fixture: a struct exercising every validation keyword the Swift emitter supports (schemas/README.md "Allowed validation keywords"), plus a nested ref, so CodegenCoverageTests can check validate() against each one.
public struct Constrained: Codable, Hashable, Sendable {
    /// A string bounded in length and matching a pattern.
    public let code: String
    /// An integer bounded inclusively.
    public let score: Int
    /// A number bounded exclusively.
    public let ratio: Double
    /// A non-empty, size-bounded array of unique strings.
    public let tags: [String]
    /// A nested ref, to exercise recursion and pointer prefixing.
    public let primaryLabel: Label

    public init(code: String, score: Int, ratio: Double, tags: [String], primaryLabel: Label) {
        self.code = code
        self.score = score
        self.ratio = ratio
        self.tags = tags
        self.primaryLabel = primaryLabel
    }

    private enum CodingKeys: String, CodingKey {
        case code
        case score
        case ratio
        case tags
        case primaryLabel
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.code = try container.decode(String.self, forKey: .code)
        self.score = try container.decode(Int.self, forKey: .score)
        self.ratio = try container.decode(Double.self, forKey: .ratio)
        self.tags = try container.decode([String].self, forKey: .tags)
        self.primaryLabel = try container.decode(Label.self, forKey: .primaryLabel)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(code, forKey: .code)
        try container.encode(score, forKey: .score)
        try container.encode(ratio, forKey: .ratio)
        try container.encode(tags, forKey: .tags)
        try container.encode(primaryLabel, forKey: .primaryLabel)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.code
            if v0.count < 2 {
                throw ValidationError(pointer: "/code", keyword: "minLength", message: "expected at least 2 character(s), got \(v0.count)")
            }
            if v0.count > 5 {
                throw ValidationError(pointer: "/code", keyword: "maxLength", message: "expected at most 5 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Z]+$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/code", keyword: "pattern", message: "does not match pattern " + "^[A-Z]+$")
            }
        }
        do {
            let v0 = self.score
            if v0 < 0 {
                throw ValidationError(pointer: "/score", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100 {
                throw ValidationError(pointer: "/score", keyword: "maximum", message: "must be <= 100, got \(v0)")
            }
        }
        do {
            let v0 = self.ratio
            if v0 <= 0 {
                throw ValidationError(pointer: "/ratio", keyword: "exclusiveMinimum", message: "must be > 0, got \(v0)")
            }
            if v0 >= 1 {
                throw ValidationError(pointer: "/ratio", keyword: "exclusiveMaximum", message: "must be < 1, got \(v0)")
            }
        }
        do {
            let v0 = self.tags
            if v0.count < 1 {
                throw ValidationError(pointer: "/tags", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 3 {
                throw ValidationError(pointer: "/tags", keyword: "maxItems", message: "expected at most 3 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/tags", keyword: "uniqueItems", message: "items must be unique")
            }
        }
        do {
            let v0 = self.primaryLabel
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/primaryLabel")
            }
        }
    }
}
