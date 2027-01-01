// GENERATED FILE - do not edit.
// Source: schemas/events/QuoteScheduleReviewed.schema.json

import Foundation

/// One human review of pickup, delivery or both for a single reading. Both changes are applied together. This never books a mover.
public struct QuoteScheduleReviewed: Codable, Hashable, Sendable {
    /// The discriminator for recording or omitting a quoted appointment.
    public let type: String
    /// The document containing the printed offer.
    public let documentId: UUID
    /// The exact quote.extracted event visible to this household member.
    public let readingId: UUID
    /// Decision about pickup. Null leaves pickup unchanged.
    public let pickup: QuoteStopDecision?
    /// Decision about delivery. Null leaves delivery unchanged. At least one stop must have a decision.
    public let delivery: QuoteStopDecision?

    public init(type: String, documentId: UUID, readingId: UUID, pickup: QuoteStopDecision?, delivery: QuoteStopDecision?) {
        self.type = type
        self.documentId = documentId
        self.readingId = readingId
        self.pickup = pickup
        self.delivery = delivery
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case documentId
        case readingId
        case pickup
        case delivery
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let documentIdString = try container.decode(String.self, forKey: .documentId)
        guard let documentIdValue = UUID(uuidString: documentIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .documentId, in: container, debugDescription: "Invalid UUID string for documentId")
        }
        self.documentId = documentIdValue
        let readingIdString = try container.decode(String.self, forKey: .readingId)
        guard let readingIdValue = UUID(uuidString: readingIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .readingId, in: container, debugDescription: "Invalid UUID string for readingId")
        }
        self.readingId = readingIdValue
        self.pickup = try container.decodeIfPresent(QuoteStopDecision.self, forKey: .pickup)
        self.delivery = try container.decodeIfPresent(QuoteStopDecision.self, forKey: .delivery)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(documentId.uuidString.lowercased(), forKey: .documentId)
        try container.encode(readingId.uuidString.lowercased(), forKey: .readingId)
        try container.encode(pickup, forKey: .pickup)
        try container.encode(delivery, forKey: .delivery)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.pickup {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/pickup")
            }
        }
        if let v0 = self.delivery {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/delivery")
            }
        }
    }
}
