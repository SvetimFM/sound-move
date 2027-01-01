// GENERATED FILE - do not edit.
// Source: schemas/events/MoveScopeRecorded.schema.json

import Foundation

/// The household’s check of items, cartons and service terms for one estimate or agreement version.
public struct MoveScopeRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Offer reviewed. An update requires a new review, even at the same price.
    public let offerId: UUID
    /// Confirmed loose line counts. Omitted rows have no answer.
    public let counts: [OfferPieceCount]
    /// Number of boxes written on the offer.
    public let quotedBoxes: Int?
    /// Current source for the household box count when several are available.
    public let boxBasis: MoveScopeRecordedBoxBasis
    /// An explicit estimate of total cartons if entered by the household.
    public let plannedBoxes: Int?
    /// Treatment of services in this offer.
    public let terms: [OfferServiceTerm]

    public init(type: String, moveId: UUID, offerId: UUID, counts: [OfferPieceCount], quotedBoxes: Int?, boxBasis: MoveScopeRecordedBoxBasis, plannedBoxes: Int?, terms: [OfferServiceTerm]) {
        self.type = type
        self.moveId = moveId
        self.offerId = offerId
        self.counts = counts
        self.quotedBoxes = quotedBoxes
        self.boxBasis = boxBasis
        self.plannedBoxes = plannedBoxes
        self.terms = terms
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case offerId
        case counts
        case quotedBoxes
        case boxBasis
        case plannedBoxes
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
        let offerIdString = try container.decode(String.self, forKey: .offerId)
        guard let offerIdValue = UUID(uuidString: offerIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .offerId, in: container, debugDescription: "Invalid UUID string for offerId")
        }
        self.offerId = offerIdValue
        self.counts = try container.decode([OfferPieceCount].self, forKey: .counts)
        self.quotedBoxes = try container.decodeIfPresent(Int.self, forKey: .quotedBoxes)
        self.boxBasis = try container.decode(MoveScopeRecordedBoxBasis.self, forKey: .boxBasis)
        self.plannedBoxes = try container.decodeIfPresent(Int.self, forKey: .plannedBoxes)
        self.terms = try container.decode([OfferServiceTerm].self, forKey: .terms)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(offerId.uuidString.lowercased(), forKey: .offerId)
        try container.encode(counts, forKey: .counts)
        try container.encode(quotedBoxes, forKey: .quotedBoxes)
        try container.encode(boxBasis, forKey: .boxBasis)
        try container.encode(plannedBoxes, forKey: .plannedBoxes)
        try container.encode(terms, forKey: .terms)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.counts
            if v0.count > 5000 {
                throw ValidationError(pointer: "/counts", keyword: "maxItems", message: "expected at most 5000 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/counts" + "/\(i1)")
                    }
                }
            }
        }
        if let v0 = self.quotedBoxes {
            if v0 < 0 {
                throw ValidationError(pointer: "/quotedBoxes", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100000 {
                throw ValidationError(pointer: "/quotedBoxes", keyword: "maximum", message: "must be <= 100000, got \(v0)")
            }
        }
        do {
            let v0 = self.boxBasis
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/boxBasis")
            }
        }
        if let v0 = self.plannedBoxes {
            if v0 < 0 {
                throw ValidationError(pointer: "/plannedBoxes", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100000 {
                throw ValidationError(pointer: "/plannedBoxes", keyword: "maximum", message: "must be <= 100000, got \(v0)")
            }
        }
        do {
            let v0 = self.terms
            if v0.count > 12 {
                throw ValidationError(pointer: "/terms", keyword: "maxItems", message: "expected at most 12 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/terms" + "/\(i1)")
                    }
                }
            }
        }
    }
}
