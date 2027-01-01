// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadLinked.schema.json

import Foundation

/// An explicit association between a prospect and one recorded offer. Deleting an association cannot delete that offer.
public struct MoverLeadLinked: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Original prospect entry.
    public let leadId: UUID
    /// Exact company details reviewed.
    public let profileId: UUID
    /// Exact offer or revision linked to this company.
    public let offerId: UUID

    public init(type: String, moveId: UUID, leadId: UUID, profileId: UUID, offerId: UUID) {
        self.type = type
        self.moveId = moveId
        self.leadId = leadId
        self.profileId = profileId
        self.offerId = offerId
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case leadId
        case profileId
        case offerId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        let leadIdString = try container.decode(String.self, forKey: .leadId)
        guard let leadIdValue = UUID(uuidString: leadIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .leadId, in: container, debugDescription: "Invalid UUID string for leadId")
        }
        self.leadId = leadIdValue
        let profileIdString = try container.decode(String.self, forKey: .profileId)
        guard let profileIdValue = UUID(uuidString: profileIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .profileId, in: container, debugDescription: "Invalid UUID string for profileId")
        }
        self.profileId = profileIdValue
        let offerIdString = try container.decode(String.self, forKey: .offerId)
        guard let offerIdValue = UUID(uuidString: offerIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .offerId, in: container, debugDescription: "Invalid UUID string for offerId")
        }
        self.offerId = offerIdValue
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(leadId.uuidString.lowercased(), forKey: .leadId)
        try container.encode(profileId.uuidString.lowercased(), forKey: .profileId)
        try container.encode(offerId.uuidString.lowercased(), forKey: .offerId)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
    }
}
