// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleSeparate.schema.json

import Foundation

/// One household decision for a kept line. The references exist only in this file. Entries are in review order for each pickup.
public struct SeattleSeparate: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// The item or carton the household kept off the load.
    public let subjectId: UUID
    /// The particular pickup observation that kept this line off the load.
    public let pickupId: UUID
    /// The complete number of pieces checked against the original line.
    public let expected: Int
    /// What the household confirmed after reviewing this record.
    public let choice: SeparateChoice

    public init(id: UUID, occurredAt: Date, subjectId: UUID, pickupId: UUID, expected: Int, choice: SeparateChoice) {
        self.id = id
        self.occurredAt = occurredAt
        self.subjectId = subjectId
        self.pickupId = pickupId
        self.expected = expected
        self.choice = choice
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case subjectId
        case pickupId
        case expected
        case choice
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        let subjectIdString = try container.decode(String.self, forKey: .subjectId)
        guard let subjectIdValue = UUID(uuidString: subjectIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .subjectId, in: container, debugDescription: "Invalid UUID string for subjectId")
        }
        self.subjectId = subjectIdValue
        let pickupIdString = try container.decode(String.self, forKey: .pickupId)
        guard let pickupIdValue = UUID(uuidString: pickupIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .pickupId, in: container, debugDescription: "Invalid UUID string for pickupId")
        }
        self.pickupId = pickupIdValue
        self.expected = try container.decode(Int.self, forKey: .expected)
        self.choice = try container.decode(SeparateChoice.self, forKey: .choice)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(subjectId.uuidString.lowercased(), forKey: .subjectId)
        try container.encode(pickupId.uuidString.lowercased(), forKey: .pickupId)
        try container.encode(expected, forKey: .expected)
        try container.encode(choice, forKey: .choice)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.expected
            if v0 < 1 {
                throw ValidationError(pointer: "/expected", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 500 {
                throw ValidationError(pointer: "/expected", keyword: "maximum", message: "must be <= 500, got \(v0)")
            }
        }
        do {
            let v0 = self.choice
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/choice")
            }
        }
    }
}
