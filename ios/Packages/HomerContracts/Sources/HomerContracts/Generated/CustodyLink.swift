// GENERATED FILE - do not edit.
// Source: schemas/common/CustodyLink.schema.json

import Foundation

/// A writing device's continuity check for one saved move entry. It omits the later server acknowledgement. It provides no signature, third-party time or proof of physical custody.
public struct CustodyLink: Codable, Hashable, Sendable {
    /// Version of the deterministic representation. A reader must understand the version before checking it.
    public let version: Int
    /// Move being checked. The event and its live subject must also belong to this move.
    public let moveId: UUID
    /// One-based position in this writing device's sequence for the move and household.
    public let position: Int
    /// Digest of the preceding entry on that device, or null at the start.
    public let previousSha256: String?
    /// Digest of the normalized entry and link as specified in the custody record decision.
    public let sha256: String

    public init(version: Int, moveId: UUID, position: Int, previousSha256: String?, sha256: String) {
        self.version = version
        self.moveId = moveId
        self.position = position
        self.previousSha256 = previousSha256
        self.sha256 = sha256
    }

    private enum CodingKeys: String, CodingKey {
        case version
        case moveId
        case position
        case previousSha256
        case sha256
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try container.decode(Int.self, forKey: .version)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        self.position = try container.decode(Int.self, forKey: .position)
        self.previousSha256 = try container.decodeIfPresent(String.self, forKey: .previousSha256)
        self.sha256 = try container.decode(String.self, forKey: .sha256)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(position, forKey: .position)
        try container.encode(previousSha256, forKey: .previousSha256)
        try container.encode(sha256, forKey: .sha256)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.version
            if v0 < 1 {
                throw ValidationError(pointer: "/version", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
        }
        do {
            let v0 = self.position
            if v0 < 1 {
                throw ValidationError(pointer: "/position", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 2147483647 {
                throw ValidationError(pointer: "/position", keyword: "maximum", message: "must be <= 2147483647, got \(v0)")
            }
        }
        if let v0 = self.previousSha256 {
            if v0.range(of: "^[a-f0-9]{64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/previousSha256", keyword: "pattern", message: "does not match pattern " + "^[a-f0-9]{64}$")
            }
        }
        do {
            let v0 = self.sha256
            if v0.range(of: "^[a-f0-9]{64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/sha256", keyword: "pattern", message: "does not match pattern " + "^[a-f0-9]{64}$")
            }
        }
    }
}
