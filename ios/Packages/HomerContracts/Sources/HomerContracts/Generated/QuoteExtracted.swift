// GENERATED FILE - do not edit.
// Source: schemas/events/QuoteExtracted.schema.json

import Foundation

/// The extract_quote task's output, after the app re-checked every fact's span against its own copy of the document text (docs/architecture/domain-model.md, 'Proposals and the commit policy'). Only verified facts are present: commit-policy v1 nulls out (or, for an array, drops) any optional money-, date-, number-, identifier- or text-bearing fact whose span did not re-verify on device. vendor.role, quoteType, basis and valuation are non-nullable in QuoteExtraction, so an unverified one is downgraded to its enum's `unknown` member instead - never left holding an ungrounded value, since quoteType in particular represents an obligation ('nothing that changes money, dates, obligations, custody or claims auto-commits without a verified span'). A fact that did not verify (including a categorical one downgraded to `unknown`) becomes a review item instead (surfaced from the move's Proposal, not this event) until the user confirms or corrects it, at which point a `quote.fact_confirmed`/`quote.fact_corrected` event adds it. At most one of these is ever committed per document - a later correction is a `quote.fact_corrected`, not a second QuoteExtracted.
public struct QuoteExtracted: Codable, Hashable, Sendable {
    /// Discriminator; always "quote.extracted".
    public let type: String
    /// The document this quote was extracted from. One document has at most one quote, so this doubles as the quote's own identity - there is no separate quoteId.
    public let documentId: UUID
    /// The quote's terms, with every unverified optional fact null and every unverified array entry removed.
    public let extraction: QuoteExtraction

    public init(type: String, documentId: UUID, extraction: QuoteExtraction) {
        self.type = type
        self.documentId = documentId
        self.extraction = extraction
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case documentId
        case extraction
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let documentIdString = try container.decode(String.self, forKey: .documentId)
        guard let documentIdValue = UUID(uuidString: documentIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .documentId, in: container, debugDescription: "Invalid UUID string for documentId")
        }
        self.documentId = documentIdValue
        self.extraction = try container.decode(QuoteExtraction.self, forKey: .extraction)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(documentId.uuidString.lowercased(), forKey: .documentId)
        try container.encode(extraction, forKey: .extraction)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.extraction
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/extraction")
            }
        }
    }
}
