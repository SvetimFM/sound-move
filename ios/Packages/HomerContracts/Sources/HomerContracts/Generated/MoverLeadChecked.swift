// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadChecked.schema.json

import Foundation

/// A review limited to the prospect, the recorded profile and a particular route. No office confirmation of an offer or payee.
public struct MoverLeadChecked: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Original prospect entry.
    public let leadId: UUID
    /// Exact company details reviewed.
    public let profileId: UUID
    /// The current versions shown for this choice. Concurrent changes remain separate until reviewed together.
    public let previousIds: [UUID]
    /// Route in effect during this review.
    public let route: MoverLeadCheckedRoute
    /// Time of the external result or resident's check.
    public let checkedAt: Date
    /// Personal review of the relevant sources, or the summary of a public registration lookup.
    public let method: MoverLeadCheckedMethod
    /// Comparison of public business names and identifiers.
    public let identity: MoverLeadCheckedIdentity
    /// A cargo or general authority listing requires separate confirmation of the specific household goods service.
    public let service: MoverLeadCheckedService
    /// Household goods in the federal cargo list, separate from service authority.
    public let cargo: MoverLeadCheckedCargo
    /// Ephemeral comparison of business numbers, without the numbers.
    public let phone: MoverLeadCheckedPhone
    /// Resident's follow-up on complaint history.
    public let complaints: MoverLeadCheckedComplaints
    /// Explicit review of the competing and earlier concerns against an independent source.
    public let addressesConcerns: Bool

    public init(type: String, moveId: UUID, leadId: UUID, profileId: UUID, previousIds: [UUID], route: MoverLeadCheckedRoute, checkedAt: Date, method: MoverLeadCheckedMethod, identity: MoverLeadCheckedIdentity, service: MoverLeadCheckedService, cargo: MoverLeadCheckedCargo, phone: MoverLeadCheckedPhone, complaints: MoverLeadCheckedComplaints, addressesConcerns: Bool) {
        self.type = type
        self.moveId = moveId
        self.leadId = leadId
        self.profileId = profileId
        self.previousIds = previousIds
        self.route = route
        self.checkedAt = checkedAt
        self.method = method
        self.identity = identity
        self.service = service
        self.cargo = cargo
        self.phone = phone
        self.complaints = complaints
        self.addressesConcerns = addressesConcerns
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case leadId
        case profileId
        case previousIds
        case route
        case checkedAt
        case method
        case identity
        case service
        case cargo
        case phone
        case complaints
        case addressesConcerns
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
        self.previousIds = try container.decode([UUID].self, forKey: .previousIds)
        self.route = try container.decode(MoverLeadCheckedRoute.self, forKey: .route)
        self.checkedAt = try container.decode(Date.self, forKey: .checkedAt)
        self.method = try container.decode(MoverLeadCheckedMethod.self, forKey: .method)
        self.identity = try container.decode(MoverLeadCheckedIdentity.self, forKey: .identity)
        self.service = try container.decode(MoverLeadCheckedService.self, forKey: .service)
        self.cargo = try container.decode(MoverLeadCheckedCargo.self, forKey: .cargo)
        self.phone = try container.decode(MoverLeadCheckedPhone.self, forKey: .phone)
        self.complaints = try container.decode(MoverLeadCheckedComplaints.self, forKey: .complaints)
        self.addressesConcerns = try container.decode(Bool.self, forKey: .addressesConcerns)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(leadId.uuidString.lowercased(), forKey: .leadId)
        try container.encode(profileId.uuidString.lowercased(), forKey: .profileId)
        try container.encode(previousIds.map { value0 in value0.uuidString.lowercased() }, forKey: .previousIds)
        try container.encode(route, forKey: .route)
        try container.encode(checkedAt, forKey: .checkedAt)
        try container.encode(method, forKey: .method)
        try container.encode(identity, forKey: .identity)
        try container.encode(service, forKey: .service)
        try container.encode(cargo, forKey: .cargo)
        try container.encode(phone, forKey: .phone)
        try container.encode(complaints, forKey: .complaints)
        try container.encode(addressesConcerns, forKey: .addressesConcerns)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.previousIds
            if v0.count > 3000 {
                throw ValidationError(pointer: "/previousIds", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/previousIds", keyword: "uniqueItems", message: "items must be unique")
            }
        }
        do {
            let v0 = self.route
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/route")
            }
        }
        do {
            let v0 = self.method
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/method")
            }
        }
        do {
            let v0 = self.identity
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/identity")
            }
        }
        do {
            let v0 = self.service
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/service")
            }
        }
        do {
            let v0 = self.cargo
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/cargo")
            }
        }
        do {
            let v0 = self.phone
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/phone")
            }
        }
        do {
            let v0 = self.complaints
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/complaints")
            }
        }
    }
}
