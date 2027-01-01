// GENERATED FILE - do not edit.
// Source: schemas/gateway/VerificationReport.schema.json

import Foundation

/// The deterministic checks run on a task's output after schema validation (docs/architecture/ai-layer.md, "Structured outputs and verification"): one entry per fact for spans, plus arithmetic and date consistency checks. Empty arrays mean the task's output has nothing of that kind to check (for example classify_document's output has no spans, arithmetic or dates at all).
public struct VerificationReport: Codable, Hashable, Sendable {
    /// One span check per fact-bearing field in the output.
    public let spans: [FactSpanCheck]
    /// Arithmetic consistency checks (for example line items vs total).
    public let arithmetic: [ArithmeticCheck]
    /// Date consistency checks (for example a window's earliest date not after its latest, or pickup not after delivery).
    public let dates: [DateCheck]

    public init(spans: [FactSpanCheck], arithmetic: [ArithmeticCheck], dates: [DateCheck]) {
        self.spans = spans
        self.arithmetic = arithmetic
        self.dates = dates
    }

    private enum CodingKeys: String, CodingKey {
        case spans
        case arithmetic
        case dates
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.spans = try container.decode([FactSpanCheck].self, forKey: .spans)
        self.arithmetic = try container.decode([ArithmeticCheck].self, forKey: .arithmetic)
        self.dates = try container.decode([DateCheck].self, forKey: .dates)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(spans, forKey: .spans)
        try container.encode(arithmetic, forKey: .arithmetic)
        try container.encode(dates, forKey: .dates)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.spans
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/spans" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.arithmetic
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/arithmetic" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.dates
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/dates" + "/\(i1)")
                    }
                }
            }
        }
    }
}
