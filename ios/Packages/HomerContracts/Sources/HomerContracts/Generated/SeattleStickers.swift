// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleStickers.schema.json

import Foundation

/// Canonical printed sticker numbers, separate from contact details and warehouse access credentials.
public struct SeattleStickers: Codable, Hashable, Sendable {
    /// Unique identity within this portable file.
    public let id: UUID
    /// Household-reported time to millisecond precision.
    public let occurredAt: Date
    /// Moving item or carton.
    public let subjectId: UUID
    /// Short printed numbers, preserving leading zeros.
    public let codes: [String]

    public init(id: UUID, occurredAt: Date, subjectId: UUID, codes: [String]) {
        self.id = id
        self.occurredAt = occurredAt
        self.subjectId = subjectId
        self.codes = codes
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case subjectId
        case codes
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
        self.codes = try container.decode([String].self, forKey: .codes)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(subjectId.uuidString.lowercased(), forKey: .subjectId)
        try container.encode(codes, forKey: .codes)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.codes
            if v0.count < 1 {
                throw ValidationError(pointer: "/codes", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 500 {
                throw ValidationError(pointer: "/codes", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/codes", keyword: "uniqueItems", message: "items must be unique")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.range(of: "^[A-Z]{0,3}[0-9]{1,6}$", options: .regularExpression) == nil {
                        throw ValidationError(pointer: "/codes" + "/\(i1)", keyword: "pattern", message: "does not match pattern " + "^[A-Z]{0,3}[0-9]{1,6}$")
                    }
                }
            }
        }
    }
}
