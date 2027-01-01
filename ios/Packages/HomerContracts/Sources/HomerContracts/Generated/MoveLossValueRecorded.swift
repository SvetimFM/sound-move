// GENERATED FILE - do not edit.
// Source: schemas/events/MoveLossValueRecorded.schema.json

import Foundation

/// Amounts entered by the resident for a specific missing or damaged item or box. These are separate from the requested remedy and do not imply payment or coverage.
public struct MoveLossValueRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// ID of the first incident report for this loss.
    public let entryId: UUID
    /// Value the resident reports declaring for this item or group.
    public let declaredValue: Money?
    /// What the resident estimates a replacement would cost.
    public let replacementCost: Money?
    /// Cost of repair according to the resident.
    public let repairEstimate: Money?

    public init(type: String, moveId: UUID, entryId: UUID, declaredValue: Money?, replacementCost: Money?, repairEstimate: Money?) {
        self.type = type
        self.moveId = moveId
        self.entryId = entryId
        self.declaredValue = declaredValue
        self.replacementCost = replacementCost
        self.repairEstimate = repairEstimate
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case entryId
        case declaredValue
        case replacementCost
        case repairEstimate
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        let entryIdString = try container.decode(String.self, forKey: .entryId)
        guard let entryIdValue = UUID(uuidString: entryIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .entryId, in: container, debugDescription: "Invalid UUID string for entryId")
        }
        self.entryId = entryIdValue
        self.declaredValue = try container.decodeIfPresent(Money.self, forKey: .declaredValue)
        self.replacementCost = try container.decodeIfPresent(Money.self, forKey: .replacementCost)
        self.repairEstimate = try container.decodeIfPresent(Money.self, forKey: .repairEstimate)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(entryId.uuidString.lowercased(), forKey: .entryId)
        try container.encode(declaredValue, forKey: .declaredValue)
        try container.encode(replacementCost, forKey: .replacementCost)
        try container.encode(repairEstimate, forKey: .repairEstimate)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.declaredValue {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/declaredValue")
            }
        }
        if let v0 = self.replacementCost {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/replacementCost")
            }
        }
        if let v0 = self.repairEstimate {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/repairEstimate")
            }
        }
    }
}
