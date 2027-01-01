// GENERATED FILE - do not edit.
// Source: schemas/events/MoveMailReviewed.schema.json

import Foundation

/// An explicit snapshot of general mail review progress. No sensitive details, recipient choices or charges.
public struct MoveMailReviewed: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Local binding to this household, both homes and the reviewed journey dates.
    public let contextKey: String
    /// One manual whole-reminder check without separate steps. Independent of filing or delivery.
    public let whole: Bool
    /// General steps this household marked reviewed, in fixed display order. Empty for a manual check or when clearing all steps.
    public let steps: [MailReviewStep]
    /// Visible mail review versions for this same trip that this decision replaces.
    public let previousIds: [UUID]

    public init(type: String, moveId: UUID, contextKey: String, whole: Bool, steps: [MailReviewStep], previousIds: [UUID]) {
        self.type = type
        self.moveId = moveId
        self.contextKey = contextKey
        self.whole = whole
        self.steps = steps
        self.previousIds = previousIds
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case contextKey
        case whole
        case steps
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
        self.contextKey = try container.decode(String.self, forKey: .contextKey)
        self.whole = try container.decode(Bool.self, forKey: .whole)
        self.steps = try container.decode([MailReviewStep].self, forKey: .steps)
        self.previousIds = try container.decode([UUID].self, forKey: .previousIds)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(contextKey, forKey: .contextKey)
        try container.encode(whole, forKey: .whole)
        try container.encode(steps, forKey: .steps)
        try container.encode(previousIds.map { value0 in value0.uuidString.lowercased() }, forKey: .previousIds)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.contextKey
            if v0.count < 64 {
                throw ValidationError(pointer: "/contextKey", keyword: "minLength", message: "expected at least 64 character(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/contextKey", keyword: "maxLength", message: "expected at most 64 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[0-9a-f]{64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/contextKey", keyword: "pattern", message: "does not match pattern " + "^[0-9a-f]{64}$")
            }
        }
        do {
            let v0 = self.steps
            if v0.count < 0 {
                throw ValidationError(pointer: "/steps", keyword: "minItems", message: "expected at least 0 item(s), got \(v0.count)")
            }
            if v0.count > 3 {
                throw ValidationError(pointer: "/steps", keyword: "maxItems", message: "expected at most 3 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/steps", keyword: "uniqueItems", message: "items must be unique")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/steps" + "/\(i1)")
                    }
                }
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
