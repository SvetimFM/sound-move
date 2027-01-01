// GENERATED FILE - do not edit.
// Source: schemas/events/MoveReservationRecorded.schema.json

import Foundation

/// A reviewed equipment, storage or labor reservation. A new revision replaces the active commitment and leaves prior terms in history.
public struct MoveReservationRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Earlier reservation in this same move.
    public let supersedesId: UUID?
    /// The local source document if it is on file.
    public let documentId: UUID?
    /// User-reviewed reservation.
    public let terms: ReservationTerms

    public init(type: String, moveId: UUID, supersedesId: UUID?, documentId: UUID?, terms: ReservationTerms) {
        self.type = type
        self.moveId = moveId
        self.supersedesId = supersedesId
        self.documentId = documentId
        self.terms = terms
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case supersedesId
        case documentId
        case terms
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        if let supersedesIdString = try container.decodeIfPresent(String.self, forKey: .supersedesId) {
            guard let supersedesIdValue = UUID(uuidString: supersedesIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .supersedesId, in: container, debugDescription: "Invalid UUID string for supersedesId")
            }
            self.supersedesId = supersedesIdValue
        } else {
            self.supersedesId = nil
        }
        if let documentIdString = try container.decodeIfPresent(String.self, forKey: .documentId) {
            guard let documentIdValue = UUID(uuidString: documentIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .documentId, in: container, debugDescription: "Invalid UUID string for documentId")
            }
            self.documentId = documentIdValue
        } else {
            self.documentId = nil
        }
        self.terms = try container.decode(ReservationTerms.self, forKey: .terms)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(supersedesId?.uuidString.lowercased(), forKey: .supersedesId)
        try container.encode(documentId?.uuidString.lowercased(), forKey: .documentId)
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
