// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleReservation.schema.json

import Foundation

/// Equipment, storage or labor bookings and revisions.
public struct SeattleReservation: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// Earlier reservation in this same move.
    public let supersedesId: UUID?
    /// User-reviewed reservation.
    public let terms: ReservationTerms

    public init(id: UUID, occurredAt: Date, supersedesId: UUID?, terms: ReservationTerms) {
        self.id = id
        self.occurredAt = occurredAt
        self.supersedesId = supersedesId
        self.terms = terms
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case supersedesId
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
        if let supersedesIdString = try container.decodeIfPresent(String.self, forKey: .supersedesId) {
            guard let supersedesIdValue = UUID(uuidString: supersedesIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .supersedesId, in: container, debugDescription: "Invalid UUID string for supersedesId")
            }
            self.supersedesId = supersedesIdValue
        } else {
            self.supersedesId = nil
        }
        self.terms = try container.decode(ReservationTerms.self, forKey: .terms)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(supersedesId?.uuidString.lowercased(), forKey: .supersedesId)
        try container.encode(terms, forKey: .terms)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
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
