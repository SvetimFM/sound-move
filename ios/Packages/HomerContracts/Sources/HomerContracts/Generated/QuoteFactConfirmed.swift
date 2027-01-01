// GENERATED FILE - do not edit.
// Source: schemas/events/QuoteFactConfirmed.schema.json

import Foundation

/// The user confirmed an unverified quote fact's model-suggested value as-is, as part of reviewing a document's extracted quote (docs/architecture/domain-model.md, 'Proposals and the commit policy': needs_review -> the user accepts, edits or rejects -> events with actor = user). `value` is the same text the model suggested; provenance on this event's envelope carries both the user's action and the model's original suggestion.
public struct QuoteFactConfirmed: Codable, Hashable, Sendable {
    /// Discriminator; always "quote.fact_confirmed".
    public let type: String
    /// The document whose quote this fact belongs to.
    public let documentId: UUID
    /// Which fact this is, as a short dotted/bracketed path matching FactSpanCheck.factPath (for example "vendor.name" or "total").
    public let factPath: String
    /// The confirmed value, as display text (for example "$4,020.00" or "June 17, 2027").
    public let value: String

    public init(type: String, documentId: UUID, factPath: String, value: String) {
        self.type = type
        self.documentId = documentId
        self.factPath = factPath
        self.value = value
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case documentId
        case factPath
        case value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let documentIdString = try container.decode(String.self, forKey: .documentId)
        guard let documentIdValue = UUID(uuidString: documentIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .documentId, in: container, debugDescription: "Invalid UUID string for documentId")
        }
        self.documentId = documentIdValue
        self.factPath = try container.decode(String.self, forKey: .factPath)
        self.value = try container.decode(String.self, forKey: .value)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(documentId.uuidString.lowercased(), forKey: .documentId)
        try container.encode(factPath, forKey: .factPath)
        try container.encode(value, forKey: .value)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.factPath
            if v0.count < 1 {
                throw ValidationError(pointer: "/factPath", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.value
            if v0.count < 1 {
                throw ValidationError(pointer: "/value", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
        }
    }
}
