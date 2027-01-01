// GENERATED FILE - do not edit.
// Source: schemas/events/MoveOfferRecorded.schema.json

import Foundation

/// An independent human record of an offer or proposed or accepted revision.
public struct MoveOfferRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Whether this is an initial quote, draft change or accepted terms.
    public let kind: MoveOfferRecordedKind
    /// Original move entry used for comparison.
    public let baselineId: UUID?
    /// Optional source PDF retained separately.
    public let documentId: UUID?
    /// Terms confirmed on device.
    public let terms: MoveTerms

    public init(type: String, moveId: UUID, kind: MoveOfferRecordedKind, baselineId: UUID?, documentId: UUID?, terms: MoveTerms) {
        self.type = type
        self.moveId = moveId
        self.kind = kind
        self.baselineId = baselineId
        self.documentId = documentId
        self.terms = terms
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case kind
        case baselineId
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
        self.kind = try container.decode(MoveOfferRecordedKind.self, forKey: .kind)
        if let baselineIdString = try container.decodeIfPresent(String.self, forKey: .baselineId) {
            guard let baselineIdValue = UUID(uuidString: baselineIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .baselineId, in: container, debugDescription: "Invalid UUID string for baselineId")
            }
            self.baselineId = baselineIdValue
        } else {
            self.baselineId = nil
        }
        if let documentIdString = try container.decodeIfPresent(String.self, forKey: .documentId) {
            guard let documentIdValue = UUID(uuidString: documentIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .documentId, in: container, debugDescription: "Invalid UUID string for documentId")
            }
            self.documentId = documentIdValue
        } else {
            self.documentId = nil
        }
        self.terms = try container.decode(MoveTerms.self, forKey: .terms)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(kind, forKey: .kind)
        try container.encode(baselineId?.uuidString.lowercased(), forKey: .baselineId)
        try container.encode(documentId?.uuidString.lowercased(), forKey: .documentId)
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
