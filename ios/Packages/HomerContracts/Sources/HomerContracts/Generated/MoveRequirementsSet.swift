// GENERATED FILE - do not edit.
// Source: schemas/events/MoveRequirementsSet.schema.json

import Foundation

/// Access details and extra services to check against each offer. Replaces the previous review for this move.
public struct MoveRequirementsSet: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Pickup property.
    public let origin: BuildingAccess
    /// Delivery property.
    public let destination: BuildingAccess
    /// Services selected explicitly, in addition to any inferred from access.
    public let services: [MovingService]

    public init(type: String, moveId: UUID, origin: BuildingAccess, destination: BuildingAccess, services: [MovingService]) {
        self.type = type
        self.moveId = moveId
        self.origin = origin
        self.destination = destination
        self.services = services
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case origin
        case destination
        case services
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        self.origin = try container.decode(BuildingAccess.self, forKey: .origin)
        self.destination = try container.decode(BuildingAccess.self, forKey: .destination)
        self.services = try container.decode([MovingService].self, forKey: .services)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(origin, forKey: .origin)
        try container.encode(destination, forKey: .destination)
        try container.encode(services, forKey: .services)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.origin
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/origin")
            }
        }
        do {
            let v0 = self.destination
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/destination")
            }
        }
        do {
            let v0 = self.services
            if v0.count > 12 {
                throw ValidationError(pointer: "/services", keyword: "maxItems", message: "expected at most 12 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/services" + "/\(i1)")
                    }
                }
            }
        }
    }
}
