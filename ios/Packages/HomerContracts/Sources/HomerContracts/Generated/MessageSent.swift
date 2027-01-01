// GENERATED FILE - do not edit.
// Source: schemas/events/MessageSent.schema.json

import Foundation

/// A drafted "Questions to send this mover" email was actually sent (docs/briefs/phase-2c-questions-to-send.md). Committed only once the user's own mail app reports the message as sent - Homer never sends mail itself, so this event exists only to record that it happened, not to cause it. Lives on the same quote document stream as the message.drafted event it refers to, keyed by the same messageId.
public struct MessageSent: Codable, Hashable, Sendable {
    /// Discriminator; always "message.sent".
    public let type: String
    /// The id of the message.drafted event this records the sending of.
    public let messageId: UUID
    /// The quote document this message belongs to, the same as its message.drafted event's own documentId.
    public let documentId: UUID
    /// When the mail composer reported the message as sent, from the device's own clock.
    public let sentAt: Date

    public init(type: String, messageId: UUID, documentId: UUID, sentAt: Date) {
        self.type = type
        self.messageId = messageId
        self.documentId = documentId
        self.sentAt = sentAt
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case messageId
        case documentId
        case sentAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let messageIdString = try container.decode(String.self, forKey: .messageId)
        guard let messageIdValue = UUID(uuidString: messageIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .messageId, in: container, debugDescription: "Invalid UUID string for messageId")
        }
        self.messageId = messageIdValue
        let documentIdString = try container.decode(String.self, forKey: .documentId)
        guard let documentIdValue = UUID(uuidString: documentIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .documentId, in: container, debugDescription: "Invalid UUID string for documentId")
        }
        self.documentId = documentIdValue
        self.sentAt = try container.decode(Date.self, forKey: .sentAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(messageId.uuidString.lowercased(), forKey: .messageId)
        try container.encode(documentId.uuidString.lowercased(), forKey: .documentId)
        try container.encode(sentAt, forKey: .sentAt)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
    }
}
