// GENERATED FILE - do not edit.
// Source: schemas/events/CaptureDeleted.schema.json

import Foundation

/// A capture was deleted. Physical deletion (ADR-0007): this event, and every other event in the capture's own stream, is removed locally and in CloudKit, along with its projection row and its blob; a subject.deleted tombstone is appended afterward as the only remaining trace.
public struct CaptureDeleted: Codable, Hashable, Sendable {
    /// Discriminator; always "capture.deleted".
    public let type: String
    /// The id of the capture that was deleted.
    public let captureId: UUID

    public init(type: String, captureId: UUID) {
        self.type = type
        self.captureId = captureId
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case captureId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let captureIdString = try container.decode(String.self, forKey: .captureId)
        guard let captureIdValue = UUID(uuidString: captureIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .captureId, in: container, debugDescription: "Invalid UUID string for captureId")
        }
        self.captureId = captureIdValue
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(captureId.uuidString.lowercased(), forKey: .captureId)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
    }
}
