// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleJournal.schema.json

import Foundation

/// Timed note from the day of a move.
public struct SeattleJournal: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// Type of milestone.
    public let kind: SeattleJournalKind
    /// Brief record without access credentials.
    public let detail: String

    public init(id: UUID, occurredAt: Date, kind: SeattleJournalKind, detail: String) {
        self.id = id
        self.occurredAt = occurredAt
        self.kind = kind
        self.detail = detail
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case kind
        case detail
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        self.kind = try container.decode(SeattleJournalKind.self, forKey: .kind)
        self.detail = try container.decode(String.self, forKey: .detail)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(kind, forKey: .kind)
        try container.encode(detail, forKey: .detail)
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
