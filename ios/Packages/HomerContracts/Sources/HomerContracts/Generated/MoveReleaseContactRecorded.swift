// GENERATED FILE - do not edit.
// Source: schemas/events/MoveReleaseContactRecorded.schema.json

import Foundation

/// A dated follow-up to a release report.
public struct MoveReleaseContactRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// The delivery report this contact belongs to.
    public let reportId: UUID
    /// One follow-up in the resident's words.
    public let contact: ReleaseContact

    public init(type: String, moveId: UUID, reportId: UUID, contact: ReleaseContact) {
        self.type = type
        self.moveId = moveId
        self.reportId = reportId
        self.contact = contact
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case reportId
        case contact
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        let reportIdString = try container.decode(String.self, forKey: .reportId)
        guard let reportIdValue = UUID(uuidString: reportIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .reportId, in: container, debugDescription: "Invalid UUID string for reportId")
        }
        self.reportId = reportIdValue
        self.contact = try container.decode(ReleaseContact.self, forKey: .contact)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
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
