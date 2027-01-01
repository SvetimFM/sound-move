// GENERATED FILE - do not edit.
// Source: schemas/events/HomeAddressSet.schema.json

import Foundation

/// A resident supplied or corrected a home location without changing its identity, rooms, size or linked moves.
public struct HomeAddressSet: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The existing home whose address is being set.
    public let homeId: UUID
    /// Current household address. City and state can be the only known details. ZZ means the country is still unknown.
    public let address: Address

    public init(type: String, homeId: UUID, address: Address) {
        self.type = type
        self.homeId = homeId
        self.address = address
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case homeId
        case address
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let homeIdString = try container.decode(String.self, forKey: .homeId)
        guard let homeIdValue = UUID(uuidString: homeIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .homeId, in: container, debugDescription: "Invalid UUID string for homeId")
        }
        self.homeId = homeIdValue
        self.address = try container.decode(Address.self, forKey: .address)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(homeId.uuidString.lowercased(), forKey: .homeId)
        try container.encode(address, forKey: .address)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.address
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/address")
            }
        }
    }
}
