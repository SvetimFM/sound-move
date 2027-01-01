// GENERATED FILE - do not edit.
// Source: schemas/events/HomeAdded.schema.json

import Foundation

/// A home was added to the household: a place the household lives, is moving from, or is moving to.
public struct HomeAdded: Codable, Hashable, Sendable {
    /// Discriminator; always "home.added".
    public let type: String
    /// The id of the home that was added.
    public let homeId: UUID
    /// The home's postal address.
    public let address: Address
    /// The kind of dwelling. Null when not yet known.
    public let kind: HomeKind?

    public init(type: String, homeId: UUID, address: Address, kind: HomeKind?) {
        self.type = type
        self.homeId = homeId
        self.address = address
        self.kind = kind
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case homeId
        case address
        case kind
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
        self.kind = try container.decodeIfPresent(HomeKind.self, forKey: .kind)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(homeId.uuidString.lowercased(), forKey: .homeId)
        try container.encode(address, forKey: .address)
        try container.encode(kind, forKey: .kind)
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
        if let v0 = self.kind {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
    }
}
