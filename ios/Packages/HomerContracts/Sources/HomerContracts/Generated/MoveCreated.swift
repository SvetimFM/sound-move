// GENERATED FILE - do not edit.
// Source: schemas/events/MoveCreated.schema.json

import Foundation

/// A new move was started between an origin and a destination home.
public struct MoveCreated: Codable, Hashable, Sendable {
    /// Discriminator; always "move.created".
    public let type: String
    /// The id of the move that was created.
    public let moveId: UUID
    /// The id of the home the household is moving from.
    public let originHomeId: UUID
    /// The id of the home the household is moving to.
    public let destinationHomeId: UUID
    /// The move's initial date window. Null when no dates have been set yet.
    public let dateWindow: DateWindow?
    /// How the household chose to capture what they're moving. Null when not yet chosen.
    public let captureIntent: CaptureIntent?

    public init(type: String, moveId: UUID, originHomeId: UUID, destinationHomeId: UUID, dateWindow: DateWindow?, captureIntent: CaptureIntent?) {
        self.type = type
        self.moveId = moveId
        self.originHomeId = originHomeId
        self.destinationHomeId = destinationHomeId
        self.dateWindow = dateWindow
        self.captureIntent = captureIntent
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case originHomeId
        case destinationHomeId
        case dateWindow
        case captureIntent
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        let originHomeIdString = try container.decode(String.self, forKey: .originHomeId)
        guard let originHomeIdValue = UUID(uuidString: originHomeIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .originHomeId, in: container, debugDescription: "Invalid UUID string for originHomeId")
        }
        self.originHomeId = originHomeIdValue
        let destinationHomeIdString = try container.decode(String.self, forKey: .destinationHomeId)
        guard let destinationHomeIdValue = UUID(uuidString: destinationHomeIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .destinationHomeId, in: container, debugDescription: "Invalid UUID string for destinationHomeId")
        }
        self.destinationHomeId = destinationHomeIdValue
        self.dateWindow = try container.decodeIfPresent(DateWindow.self, forKey: .dateWindow)
        self.captureIntent = try container.decodeIfPresent(CaptureIntent.self, forKey: .captureIntent)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(originHomeId.uuidString.lowercased(), forKey: .originHomeId)
        try container.encode(destinationHomeId.uuidString.lowercased(), forKey: .destinationHomeId)
        try container.encode(dateWindow, forKey: .dateWindow)
        try container.encode(captureIntent, forKey: .captureIntent)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.dateWindow {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/dateWindow")
            }
        }
        if let v0 = self.captureIntent {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/captureIntent")
            }
        }
    }
}
