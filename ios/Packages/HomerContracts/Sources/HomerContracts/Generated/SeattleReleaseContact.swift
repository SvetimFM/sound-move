// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleReleaseContact.schema.json

import Foundation

/// A reported contact on a portable delivery record.
public struct SeattleReleaseContact: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// The delivery report this contact belongs to.
    public let reportId: UUID
    /// One follow-up in the resident's words.
    public let contact: ReleaseContact

    public init(id: UUID, occurredAt: Date, reportId: UUID, contact: ReleaseContact) {
        self.id = id
        self.occurredAt = occurredAt
        self.reportId = reportId
        self.contact = contact
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case reportId
        case contact
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        let reportIdString = try container.decode(String.self, forKey: .reportId)
        guard let reportIdValue = UUID(uuidString: reportIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .reportId, in: container, debugDescription: "Invalid UUID string for reportId")
        }
        self.reportId = reportIdValue
        self.contact = try container.decode(ReleaseContact.self, forKey: .contact)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(reportId.uuidString.lowercased(), forKey: .reportId)
        try container.encode(contact, forKey: .contact)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.contact
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/contact")
            }
        }
    }
}
