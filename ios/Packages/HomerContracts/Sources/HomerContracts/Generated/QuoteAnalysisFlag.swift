// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisFlag.schema.json

import Foundation

/// One risk flag committed as part of a QuoteAnalysis (docs/briefs/phase-1d-diff-and-risk.md deliverable 3): a severity, a plain-language explanation that assists rather than accuses, and which facts it rests on. Mirrors HomerDomain's own QuoteRiskFlag/QuoteRiskSource, flattened to a serializable shape: `sourceFactPaths` holds a quote fact path (for example "vendor.role") when the flag rests on one or more quote facts, a "vendorRegistration." - prefixed field name when it rests on the FMCSA registration, and is empty when it rests on the household/quote inventory comparison as a whole (there is no single fact to point to).
public struct QuoteAnalysisFlag: Codable, Hashable, Sendable {
    /// Which risk rule produced this flag.
    public let rule: QuoteAnalysisRiskRule
    /// How urgently this flag needs the user's attention. `critical` is most urgent.
    public let severity: QuoteAnalysisFlagSeverity
    /// Plain-language text shown to the user: what this means and why it matters, never an accusation.
    public let explanation: String
    /// The fact path(s) this flag rests on, for "tap to source": a quote fact path, a "vendorRegistration."-prefixed field name, or empty for the inventory comparison as a whole.
    public let sourceFactPaths: [String]

    public init(rule: QuoteAnalysisRiskRule, severity: QuoteAnalysisFlagSeverity, explanation: String, sourceFactPaths: [String]) {
        self.rule = rule
        self.severity = severity
        self.explanation = explanation
        self.sourceFactPaths = sourceFactPaths
    }

    private enum CodingKeys: String, CodingKey {
        case rule
        case severity
        case explanation
        case sourceFactPaths
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.rule = try container.decode(QuoteAnalysisRiskRule.self, forKey: .rule)
        self.severity = try container.decode(QuoteAnalysisFlagSeverity.self, forKey: .severity)
        self.explanation = try container.decode(String.self, forKey: .explanation)
        self.sourceFactPaths = try container.decode([String].self, forKey: .sourceFactPaths)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rule, forKey: .rule)
        try container.encode(severity, forKey: .severity)
        try container.encode(explanation, forKey: .explanation)
        try container.encode(sourceFactPaths, forKey: .sourceFactPaths)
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
            let v0 = self.severity
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/severity")
            }
        }
        do {
            let v0 = self.explanation
            if v0.count < 1 {
                throw ValidationError(pointer: "/explanation", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.sourceFactPaths
            if v0.count > 20 {
                throw ValidationError(pointer: "/sourceFactPaths", keyword: "maxItems", message: "expected at most 20 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/sourceFactPaths" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                }
            }
        }
    }
}
