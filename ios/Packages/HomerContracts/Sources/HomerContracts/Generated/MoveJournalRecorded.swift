// GENERATED FILE - do not edit.
// Source: schemas/events/MoveJournalRecorded.schema.json

import Foundation

/// A timestamped fact or note reported by the user.
public struct MoveJournalRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Type of milestone.
    public let kind: MoveJournalRecordedKind
    /// Brief record without access credentials.
    public let detail: String
    /// Optional related photograph.
    public let captureId: UUID?

    public init(type: String, moveId: UUID, kind: MoveJournalRecordedKind, detail: String, captureId: UUID?) {
        self.type = type
        self.moveId = moveId
        self.kind = kind
        self.detail = detail
        self.captureId = captureId
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case kind
        case detail
        case captureId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        self.kind = try container.decode(MoveJournalRecordedKind.self, forKey: .kind)
        self.detail = try container.decode(String.self, forKey: .detail)
        if let captureIdString = try container.decodeIfPresent(String.self, forKey: .captureId) {
            guard let captureIdValue = UUID(uuidString: captureIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .captureId, in: container, debugDescription: "Invalid UUID string for captureId")
            }
            self.captureId = captureIdValue
        } else {
            self.captureId = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(kind, forKey: .kind)
        try container.encode(detail, forKey: .detail)
        try container.encode(captureId?.uuidString.lowercased(), forKey: .captureId)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.kind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
        do {
            let v0 = self.detail
            if v0.count < 1 {
                throw ValidationError(pointer: "/detail", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 500 {
                throw ValidationError(pointer: "/detail", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
    }
}
