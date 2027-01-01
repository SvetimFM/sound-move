// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleScope.schema.json

import Foundation

/// Reviewed inventory and charge treatment, one worksheet per offer.
public struct SeattleScope: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// Offer reviewed. An update requires a new review, even at the same price.
    public let offerId: UUID
    /// Confirmed loose line counts. Omitted rows have no answer.
    public let counts: [OfferPieceCount]
    /// Number of boxes written on the offer.
    public let quotedBoxes: Int?
    /// Current source for the household box count when several are available.
    public let boxBasis: SeattleScopeBoxBasis
    /// An explicit estimate of total cartons if entered by the household.
    public let plannedBoxes: Int?
    /// Treatment of services in this offer.
    public let terms: [OfferServiceTerm]

    public init(id: UUID, occurredAt: Date, offerId: UUID, counts: [OfferPieceCount], quotedBoxes: Int?, boxBasis: SeattleScopeBoxBasis, plannedBoxes: Int?, terms: [OfferServiceTerm]) {
        self.id = id
        self.occurredAt = occurredAt
        self.offerId = offerId
        self.counts = counts
        self.quotedBoxes = quotedBoxes
        self.boxBasis = boxBasis
        self.plannedBoxes = plannedBoxes
        self.terms = terms
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case offerId
        case counts
        case quotedBoxes
        case boxBasis
        case plannedBoxes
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
        let offerIdString = try container.decode(String.self, forKey: .offerId)
        guard let offerIdValue = UUID(uuidString: offerIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .offerId, in: container, debugDescription: "Invalid UUID string for offerId")
        }
        self.offerId = offerIdValue
        self.counts = try container.decode([OfferPieceCount].self, forKey: .counts)
        self.quotedBoxes = try container.decodeIfPresent(Int.self, forKey: .quotedBoxes)
        self.boxBasis = try container.decode(SeattleScopeBoxBasis.self, forKey: .boxBasis)
        self.plannedBoxes = try container.decodeIfPresent(Int.self, forKey: .plannedBoxes)
        self.terms = try container.decode([OfferServiceTerm].self, forKey: .terms)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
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
            if v0.count > 1000 {
                throw ValidationError(pointer: "/counts", keyword: "maxItems", message: "expected at most 1000 item(s), got \(v0.count)")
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
