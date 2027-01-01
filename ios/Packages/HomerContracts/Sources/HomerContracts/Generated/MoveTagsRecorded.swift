// GENERATED FILE - do not edit.
// Source: schemas/events/MoveTagsRecorded.schema.json

import Foundation

/// A resident's transcription of carrier inventory stickers on one line. These tags never change the app's box identity or indicate custody.
public struct MoveTagsRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// The item group or numbered carton reviewed by the resident.
    public let subjectId: UUID
    /// Kind of inventory line.
    public let subject: MoveTagsRecordedSubject
    /// How many pieces were on this inventory line during review.
    public let expected: Int
    /// Exactly the current tag versions for this one subject, as shown to the resident.
    public let previousIds: [UUID]
    /// One unique canonical sticker per tagged piece, empty to clear the assignment. No addresses, account data, passcodes or free text.
    public let codes: [String]

    public init(type: String, moveId: UUID, subjectId: UUID, subject: MoveTagsRecordedSubject, expected: Int, previousIds: [UUID], codes: [String]) {
        self.type = type
        self.moveId = moveId
        self.subjectId = subjectId
        self.subject = subject
        self.expected = expected
        self.previousIds = previousIds
        self.codes = codes
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case subjectId
        case subject
        case expected
        case previousIds
        case codes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        let subjectIdString = try container.decode(String.self, forKey: .subjectId)
        guard let subjectIdValue = UUID(uuidString: subjectIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .subjectId, in: container, debugDescription: "Invalid UUID string for subjectId")
        }
        self.subjectId = subjectIdValue
        self.subject = try container.decode(MoveTagsRecordedSubject.self, forKey: .subject)
        self.expected = try container.decode(Int.self, forKey: .expected)
        self.previousIds = try container.decode([UUID].self, forKey: .previousIds)
        self.codes = try container.decode([String].self, forKey: .codes)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(subjectId.uuidString.lowercased(), forKey: .subjectId)
        try container.encode(subject, forKey: .subject)
        try container.encode(expected, forKey: .expected)
        try container.encode(previousIds.map { value0 in value0.uuidString.lowercased() }, forKey: .previousIds)
        try container.encode(codes, forKey: .codes)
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
            let v0 = self.previousIds
            if v0.count > 3000 {
                throw ValidationError(pointer: "/previousIds", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/previousIds", keyword: "uniqueItems", message: "items must be unique")
            }
        }
        do {
            let v0 = self.codes
            if v0.count > 500 {
                throw ValidationError(pointer: "/codes", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/codes", keyword: "uniqueItems", message: "items must be unique")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.range(of: "^(?:[A-Z]{0,2}|RED|BLU|ORG|WHT|GRN|YEL|BLK|PNK|GLD|SLV|BRN|TAN|PUR)[0-9]{1,6}$", options: .regularExpression) == nil {
                        throw ValidationError(pointer: "/codes" + "/\(i1)", keyword: "pattern", message: "does not match pattern " + "^(?:[A-Z]{0,2}|RED|BLU|ORG|WHT|GRN|YEL|BLK|PNK|GLD|SLV|BRN|TAN|PUR)[0-9]{1,6}$")
                    }
                }
            }
        }
    }
}
