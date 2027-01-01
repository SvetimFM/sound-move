// GENERATED FILE - do not edit.
// Source: schemas/ai/ClassifyDocumentOutput.schema.json

import Foundation

/// The output of the classify_document task: what kind of document this is, and how confident the model is. Pick the single best-fitting kind; use "other" only when none of the specific kinds fit at all.
public struct ClassifyDocumentOutput: Codable, Hashable, Sendable {
    /// The document's kind.
    public let kind: DocumentKind
    /// How confident the model is in `kind`, from 0 (no confidence) to 1 (certain).
    public let confidence: Double

    public init(kind: DocumentKind, confidence: Double) {
        self.kind = kind
        self.confidence = confidence
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case confidence
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try container.decode(DocumentKind.self, forKey: .kind)
        self.confidence = try container.decode(Double.self, forKey: .confidence)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(confidence, forKey: .confidence)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.kind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
        do {
            let v0 = self.confidence
            if v0 < 0 {
                throw ValidationError(pointer: "/confidence", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 1 {
                throw ValidationError(pointer: "/confidence", keyword: "maximum", message: "must be <= 1, got \(v0)")
            }
        }
    }
}
