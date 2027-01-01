// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleNeeds.schema.json

import Foundation

/// Current household access and service needs for this route.
public struct SeattleNeeds: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// Pickup property.
    public let origin: BuildingAccess
    /// Delivery property.
    public let destination: BuildingAccess
    /// Services selected explicitly, in addition to any inferred from access.
    public let services: [MovingService]

    public init(id: UUID, occurredAt: Date, origin: BuildingAccess, destination: BuildingAccess, services: [MovingService]) {
        self.id = id
        self.occurredAt = occurredAt
        self.origin = origin
        self.destination = destination
        self.services = services
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case origin
        case destination
        case services
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        self.origin = try container.decode(BuildingAccess.self, forKey: .origin)
        self.destination = try container.decode(BuildingAccess.self, forKey: .destination)
        self.services = try container.decode([MovingService].self, forKey: .services)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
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
