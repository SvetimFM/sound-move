// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisCheckNote.schema.json

import Foundation

/// A risk rule that would fire or clear if a fact were verified, but can't yet because the fact hasn't been re-checked against its source on device (docs/briefs/phase-1d-diff-and-risk.md: an unverified fact can't trigger or clear a flag; instead it adds a 'check this' note). Mirrors HomerDomain's own QuoteRiskCheckNote.
public struct QuoteAnalysisCheckNote: Codable, Hashable, Sendable {
    /// Which risk rule this note is about.
    public let rule: QuoteAnalysisRiskRule
    /// Every unverified fact path behind this note (for example both "deposit" and "total" when both are unverified).
    public let factPaths: [String]
    /// Plain-language text explaining what still needs confirming before this rule can decide.
    public let note: String

    public init(rule: QuoteAnalysisRiskRule, factPaths: [String], note: String) {
        self.rule = rule
        self.factPaths = factPaths
        self.note = note
    }

    private enum CodingKeys: String, CodingKey {
        case rule
        case factPaths
        case note
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.rule = try container.decode(QuoteAnalysisRiskRule.self, forKey: .rule)
        self.factPaths = try container.decode([String].self, forKey: .factPaths)
        self.note = try container.decode(String.self, forKey: .note)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rule, forKey: .rule)
        try container.encode(factPaths, forKey: .factPaths)
        try container.encode(note, forKey: .note)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.rule
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/rule")
            }
        }
        do {
            let v0 = self.factPaths
            if v0.count < 1 {
                throw ValidationError(pointer: "/factPaths", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 20 {
                throw ValidationError(pointer: "/factPaths", keyword: "maxItems", message: "expected at most 20 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/factPaths" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                }
            }
        }
        do {
            let v0 = self.note
            if v0.count < 1 {
                throw ValidationError(pointer: "/note", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
        }
    }
}
