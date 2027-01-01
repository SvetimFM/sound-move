// GENERATED FILE - do not edit.
// Source: schemas/events/MovePlanSelected.schema.json

import Foundation

/// How the user intends to move and which tradeoffs matter.
public struct MovePlanSelected: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Transport method.
    public let method: MovePlanSelectedMethod
    /// Who packs the belongings.
    public let packing: MovePlanSelectedPacking
    /// Most important constraint.
    public let priority: MovePlanSelectedPriority
    /// Selected estimate or agreed revision.
    public let offerId: UUID?
    /// Practical limits confirmed with this plan. Older records have no answers.
    public let preferences: MovePreferences?

    public init(type: String, moveId: UUID, method: MovePlanSelectedMethod, packing: MovePlanSelectedPacking, priority: MovePlanSelectedPriority, offerId: UUID?, preferences: MovePreferences?) {
        self.type = type
        self.moveId = moveId
        self.method = method
        self.packing = packing
        self.priority = priority
        self.offerId = offerId
        self.preferences = preferences
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case method
        case packing
        case priority
        case offerId
        case preferences
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        self.method = try container.decode(MovePlanSelectedMethod.self, forKey: .method)
        self.packing = try container.decode(MovePlanSelectedPacking.self, forKey: .packing)
        self.priority = try container.decode(MovePlanSelectedPriority.self, forKey: .priority)
        if let offerIdString = try container.decodeIfPresent(String.self, forKey: .offerId) {
            guard let offerIdValue = UUID(uuidString: offerIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .offerId, in: container, debugDescription: "Invalid UUID string for offerId")
            }
            self.offerId = offerIdValue
        } else {
            self.offerId = nil
        }
        self.preferences = try container.decodeIfPresent(MovePreferences.self, forKey: .preferences)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(method, forKey: .method)
        try container.encode(packing, forKey: .packing)
        try container.encode(priority, forKey: .priority)
        try container.encode(offerId?.uuidString.lowercased(), forKey: .offerId)
        try container.encode(preferences, forKey: .preferences)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.method
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/method")
            }
        }
        do {
            let v0 = self.packing
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/packing")
            }
        }
        do {
            let v0 = self.priority
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/priority")
            }
        }
        if let v0 = self.preferences {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/preferences")
            }
        }
    }
}
