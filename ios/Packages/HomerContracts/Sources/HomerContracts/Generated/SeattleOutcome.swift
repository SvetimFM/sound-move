// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleOutcome.schema.json

import Foundation

/// User-entered status or remedy for a request or problem.
public struct SeattleOutcome: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// The disputed observation, charge or delivery report.
    public let entryId: UUID
    /// State explicitly recorded.
    public let state: SeattleOutcomeState
    /// Desired remedy or recorded resolution.
    public let remedy: String?
    /// Amount requested by the household.
    public let amount: Money?

    public init(id: UUID, occurredAt: Date, entryId: UUID, state: SeattleOutcomeState, remedy: String?, amount: Money?) {
        self.id = id
        self.occurredAt = occurredAt
        self.entryId = entryId
        self.state = state
        self.remedy = remedy
        self.amount = amount
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case entryId
        case state
        case remedy
        case amount
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        let entryIdString = try container.decode(String.self, forKey: .entryId)
        guard let entryIdValue = UUID(uuidString: entryIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .entryId, in: container, debugDescription: "Invalid UUID string for entryId")
        }
        self.entryId = entryIdValue
        self.state = try container.decode(SeattleOutcomeState.self, forKey: .state)
        self.remedy = try container.decodeIfPresent(String.self, forKey: .remedy)
        self.amount = try container.decodeIfPresent(Money.self, forKey: .amount)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(entryId.uuidString.lowercased(), forKey: .entryId)
        try container.encode(state, forKey: .state)
        try container.encode(remedy, forKey: .remedy)
        try container.encode(amount, forKey: .amount)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.state
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/state")
            }
        }
        if let v0 = self.remedy {
            if v0.count < 1 {
                throw ValidationError(pointer: "/remedy", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 300 {
                throw ValidationError(pointer: "/remedy", keyword: "maxLength", message: "expected at most 300 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.amount {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/amount")
            }
        }
    }
}
