// GENERATED FILE - do not edit.
// Source: schemas/events/MoveDateWindowChanged.schema.json

import Foundation

/// A move's date window was changed after the move was created, for example when a vendor confirms firm dates or a member narrows their flexibility.
public struct MoveDateWindowChanged: Codable, Hashable, Sendable {
    /// Discriminator; always "move.date_window_changed".
    public let type: String
    /// The id of the move whose date window changed.
    public let moveId: UUID
    /// The move's new date window.
    public let dateWindow: DateWindow
    /// A short human-readable explanation of why the window changed (for example "vendor confirmed pickup date"). Null when no reason was recorded.
    public let reason: String?

    public init(type: String, moveId: UUID, dateWindow: DateWindow, reason: String?) {
        self.type = type
        self.moveId = moveId
        self.dateWindow = dateWindow
        self.reason = reason
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case dateWindow
        case reason
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        self.dateWindow = try container.decode(DateWindow.self, forKey: .dateWindow)
        self.reason = try container.decodeIfPresent(String.self, forKey: .reason)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(dateWindow, forKey: .dateWindow)
        try container.encode(reason, forKey: .reason)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.dateWindow
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/dateWindow")
            }
        }
    }
}
