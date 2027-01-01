// GENERATED FILE - do not edit.
// Source: schemas/events/SubjectDeleted.schema.json

import Foundation

/// A content-free tombstone recording that a subject was deleted (ADR-0007). The local transaction removes its content and queues any remote copies for deletion. Other records can retain an ID-only reference.
public struct SubjectDeleted: Codable, Hashable, Sendable {
    /// Discriminator; always "subject.deleted".
    public let type: String
    /// What kind of subject was deleted. Captures, documents, boxes, inventory items and individual move entries can be erased.
    public let subjectType: SubjectDeletedSubjectType
    /// The id of the deleted subject.
    public let subjectId: UUID

    public init(type: String, subjectType: SubjectDeletedSubjectType, subjectId: UUID) {
        self.type = type
        self.subjectType = subjectType
        self.subjectId = subjectId
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case subjectType
        case subjectId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.subjectType = try container.decode(SubjectDeletedSubjectType.self, forKey: .subjectType)
        let subjectIdString = try container.decode(String.self, forKey: .subjectId)
        guard let subjectIdValue = UUID(uuidString: subjectIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .subjectId, in: container, debugDescription: "Invalid UUID string for subjectId")
        }
        self.subjectId = subjectIdValue
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(subjectType, forKey: .subjectType)
        try container.encode(subjectId.uuidString.lowercased(), forKey: .subjectId)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.subjectType
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/subjectType")
            }
        }
    }
}
