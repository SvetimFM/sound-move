// GENERATED FILE - do not edit.
// Source: schemas/common/OfferServiceTerm.schema.json

import Foundation

/// How one service appears in a specific offer. The amounts describe a separate charge for the whole service if stated.
public struct OfferServiceTerm: Codable, Hashable, Sendable {
    /// Which charge or access detail.
    public let service: MovingService
    /// Whether it is included, priced separately, excluded or unclear.
    public let treatment: OfferServiceTermTreatment
    /// Low end of a stated separate charge. A flat price has equal endpoints.
    public let low: Money?
    /// High end of the stated charge. No assumptions about unstated costs.
    public let high: Money?

    public init(service: MovingService, treatment: OfferServiceTermTreatment, low: Money?, high: Money?) {
        self.service = service
        self.treatment = treatment
        self.low = low
        self.high = high
    }

    private enum CodingKeys: String, CodingKey {
        case service
        case treatment
        case low
        case high
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.service = try container.decode(MovingService.self, forKey: .service)
        self.treatment = try container.decode(OfferServiceTermTreatment.self, forKey: .treatment)
        self.low = try container.decodeIfPresent(Money.self, forKey: .low)
        self.high = try container.decodeIfPresent(Money.self, forKey: .high)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(service, forKey: .service)
        try container.encode(treatment, forKey: .treatment)
        try container.encode(low, forKey: .low)
        try container.encode(high, forKey: .high)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.service
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/service")
            }
        }
        do {
            let v0 = self.treatment
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/treatment")
            }
        }
        if let v0 = self.low {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/low")
            }
        }
        if let v0 = self.high {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/high")
            }
        }
    }
}
