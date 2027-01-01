// GENERATED FILE - do not edit.
// Source: schemas/common/Provenance.schema.json

import Foundation

/// The audit trail for one committed fact: where it came from and what produced it, plus an optional confidence. Every event's `provenance` array holds at least one of these, and every projector must be able to show a user "why do we believe this?" by following it back to its source.
public struct Provenance: Codable, Hashable, Sendable {
    /// The origin of the fact: its kind, instance id and location within it.
    public let source: SourceRef
    /// What produced the fact from its source: a model task, a deterministic rule, or a human.
    public let extractor: Extractor
    /// How confident the extractor is that the fact is correct, from 0 (no confidence) to 1 (certain). Null for human input and for deterministic rules, which do not produce a confidence score.
    public let confidence: Double?

    public init(source: SourceRef, extractor: Extractor, confidence: Double?) {
        self.source = source
        self.extractor = extractor
        self.confidence = confidence
    }

    private enum CodingKeys: String, CodingKey {
        case source
        case extractor
        case confidence
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.source = try container.decode(SourceRef.self, forKey: .source)
        self.extractor = try container.decode(Extractor.self, forKey: .extractor)
        self.confidence = try container.decodeIfPresent(Double.self, forKey: .confidence)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(source, forKey: .source)
        try container.encode(extractor, forKey: .extractor)
        try container.encode(confidence, forKey: .confidence)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.source
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/source")
            }
        }
        do {
            let v0 = self.extractor
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/extractor")
            }
        }
        if let v0 = self.confidence {
            if v0 < 0 {
                throw ValidationError(pointer: "/confidence", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 1 {
                throw ValidationError(pointer: "/confidence", keyword: "maximum", message: "must be <= 1, got \(v0)")
            }
        }
    }
}
