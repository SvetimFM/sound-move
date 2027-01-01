// GENERATED FILE - do not edit.
// Source: schemas/events/MoveSeparateRecorded.schema.json

import Foundation

/// A reviewed household check tied to one off-load decision. A personal arrival leaves the carrier handoff unchanged.
public struct MoveSeparateRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Kind of inventory line.
    public let subject: MoveSeparateRecordedSubject
    /// The item or carton the household kept off the load.
    public let subjectId: UUID
    /// The particular pickup observation that kept this line off the load.
    public let pickupId: UUID
    /// The complete number of pieces checked against the original line.
    public let expected: Int
    /// What the household confirmed after reviewing this record.
    public let choice: SeparateChoice
    /// All current separate check versions reviewed for this pickup and this subject.
    public let previousIds: [UUID]

    public init(type: String, moveId: UUID, subject: MoveSeparateRecordedSubject, subjectId: UUID, pickupId: UUID, expected: Int, choice: SeparateChoice, previousIds: [UUID]) {
        self.type = type
        self.moveId = moveId
        self.subject = subject
        self.subjectId = subjectId
        self.pickupId = pickupId
        self.expected = expected
        self.choice = choice
        self.previousIds = previousIds
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case subject
        case subjectId
        case pickupId
        case expected
        case choice
        case previousIds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        self.subject = try container.decode(MoveSeparateRecordedSubject.self, forKey: .subject)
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
        self.previousIds = try container.decode([UUID].self, forKey: .previousIds)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(subject, forKey: .subject)
        try container.encode(subjectId.uuidString.lowercased(), forKey: .subjectId)
        try container.encode(pickupId.uuidString.lowercased(), forKey: .pickupId)
        try container.encode(expected, forKey: .expected)
        try container.encode(choice, forKey: .choice)
        try container.encode(previousIds.map { value0 in value0.uuidString.lowercased() }, forKey: .previousIds)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.subject
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/subject")
            }
        }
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
        do {
            let v0 = self.previousIds
            if v0.count > 3000 {
                throw ValidationError(pointer: "/previousIds", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/previousIds", keyword: "uniqueItems", message: "items must be unique")
            }
        }
    }
}
