// GENERATED FILE - do not edit.
// Source: schemas/events/QuoteFactCorrected.schema.json

import Foundation

/// The user corrected a quote fact to a different value than the model suggested, as part of reviewing a document's extracted quote (docs/architecture/domain-model.md, 'Proposals and the commit policy'). `previousValue` keeps what the model said next to what the user says is true - domain-model.md: 'the most valuable eval data we will get, used only with consent.'
public struct QuoteFactCorrected: Codable, Hashable, Sendable {
    /// Discriminator; always "quote.fact_corrected".
    public let type: String
    /// The document whose quote this fact belongs to.
    public let documentId: UUID
    /// Which fact this is, as a short dotted/bracketed path matching FactSpanCheck.factPath (for example "vendor.name" or "total").
    public let factPath: String
    /// The user's corrected value, as display text.
    public let value: String
    /// What the model suggested for this fact, as display text. Null when the model suggested no value at all (for example the user is adding a fact the extraction missed entirely).
    public let previousValue: String?

    public init(type: String, documentId: UUID, factPath: String, value: String, previousValue: String?) {
        self.type = type
        self.documentId = documentId
        self.factPath = factPath
        self.value = value
        self.previousValue = previousValue
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case documentId
        case factPath
        case value
        case previousValue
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
        self.previousValue = try container.decodeIfPresent(String.self, forKey: .previousValue)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(documentId.uuidString.lowercased(), forKey: .documentId)
        try container.encode(factPath, forKey: .factPath)
        try container.encode(value, forKey: .value)
        try container.encode(previousValue, forKey: .previousValue)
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
