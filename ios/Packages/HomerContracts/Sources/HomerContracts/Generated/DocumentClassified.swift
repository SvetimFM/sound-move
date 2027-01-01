// GENERATED FILE - do not edit.
// Source: schemas/events/DocumentClassified.schema.json

import Foundation

/// What kind of document this is. Usually the classify_document task (packages/ai, run on the gateway) proposed it, and the commit policy's classification rule (kind is a quote, confidence >= 0.9) auto-committed it - confidence is then always >= 0.9. The task, model and run id for a model-sourced classification are recorded separately by a `task.run_recorded` event on the owning move, not repeated here. When classify_document returned low confidence, or a kind this phase doesn't process, the user answers "What is this document?" directly instead (DocumentCommands.recordUserClassification) - this event is reused for that too, with confidence 1.0 and the envelope's own provenance carrying `actor: user` rather than a model's.
public struct DocumentClassified: Codable, Hashable, Sendable {
    /// Discriminator; always "document.classified".
    public let type: String
    /// The document this classification is for.
    public let documentId: UUID
    /// The document's classified kind.
    public let kind: DocumentKind
    /// How confident the model was in `kind`, from 0 (no confidence) to 1 (certain). Always >= 0.9 here - the commit policy's auto-commit threshold for classification.
    public let confidence: Double

    public init(type: String, documentId: UUID, kind: DocumentKind, confidence: Double) {
        self.type = type
        self.documentId = documentId
        self.kind = kind
        self.confidence = confidence
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case documentId
        case kind
        case confidence
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let documentIdString = try container.decode(String.self, forKey: .documentId)
        guard let documentIdValue = UUID(uuidString: documentIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .documentId, in: container, debugDescription: "Invalid UUID string for documentId")
        }
        self.documentId = documentIdValue
        self.kind = try container.decode(DocumentKind.self, forKey: .kind)
        self.confidence = try container.decode(Double.self, forKey: .confidence)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(documentId.uuidString.lowercased(), forKey: .documentId)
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
