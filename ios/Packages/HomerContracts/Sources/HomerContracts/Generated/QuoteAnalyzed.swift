// GENERATED FILE - do not edit.
// Source: schemas/events/QuoteAnalyzed.schema.json

import Foundation

/// A quote's analysis against the household's own inventory, the risk rules and the realistic cost range (docs/briefs/phase-1d-diff-and-risk.md; docs/briefs/phase-1d-wiring.md deliverable 2). Recomputed whenever a quote is committed or corrected, items change, or a vendor is verified - but committed only when the result differs from the last one (deterministic and idempotent), so this event never fires on every recompute. Lives on the quote's own document stream, like quote.extracted.
public struct QuoteAnalyzed: Codable, Hashable, Sendable {
    /// Discriminator; always "quote.analyzed".
    public let type: String
    /// The document whose quote this analysis is for.
    public let documentId: UUID
    /// The analysis itself.
    public let analysis: QuoteAnalysis

    public init(type: String, documentId: UUID, analysis: QuoteAnalysis) {
        self.type = type
        self.documentId = documentId
        self.analysis = analysis
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case documentId
        case analysis
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let documentIdString = try container.decode(String.self, forKey: .documentId)
        guard let documentIdValue = UUID(uuidString: documentIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .documentId, in: container, debugDescription: "Invalid UUID string for documentId")
        }
        self.documentId = documentIdValue
        self.analysis = try container.decode(QuoteAnalysis.self, forKey: .analysis)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(documentId.uuidString.lowercased(), forKey: .documentId)
        try container.encode(analysis, forKey: .analysis)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.analysis
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/analysis")
            }
        }
    }
}
