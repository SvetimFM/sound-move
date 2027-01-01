// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleOffer.schema.json

import Foundation

/// A representation entered by a person. Earlier versions retain their identity.
public struct SeattleOffer: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// Whether this is an initial quote, draft change or accepted terms.
    public let kind: SeattleOfferKind
    /// Original move entry used for comparison.
    public let baselineId: UUID?
    /// Terms confirmed on device.
    public let terms: MoveTerms

    public init(id: UUID, occurredAt: Date, kind: SeattleOfferKind, baselineId: UUID?, terms: MoveTerms) {
        self.id = id
        self.occurredAt = occurredAt
        self.kind = kind
        self.baselineId = baselineId
        self.terms = terms
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case kind
        case baselineId
        case terms
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        self.kind = try container.decode(SeattleOfferKind.self, forKey: .kind)
        if let baselineIdString = try container.decodeIfPresent(String.self, forKey: .baselineId) {
            guard let baselineIdValue = UUID(uuidString: baselineIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .baselineId, in: container, debugDescription: "Invalid UUID string for baselineId")
            }
            self.baselineId = baselineIdValue
        } else {
            self.baselineId = nil
        }
        self.terms = try container.decode(MoveTerms.self, forKey: .terms)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(kind, forKey: .kind)
        try container.encode(baselineId?.uuidString.lowercased(), forKey: .baselineId)
        try container.encode(terms, forKey: .terms)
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
            let v0 = self.terms
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/terms")
            }
        }
    }
}
