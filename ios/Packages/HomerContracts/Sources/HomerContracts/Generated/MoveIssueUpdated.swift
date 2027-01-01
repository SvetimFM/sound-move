// GENERATED FILE - do not edit.
// Source: schemas/events/MoveIssueUpdated.schema.json

import Foundation

/// Tracks a dispute without treating sharing a draft as submission.
public struct MoveIssueUpdated: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// The disputed observation, charge or delivery report.
    public let entryId: UUID
    /// State explicitly recorded.
    public let state: MoveIssueUpdatedState
    /// Desired remedy or recorded resolution.
    public let remedy: String?
    /// Amount requested by the household.
    public let amount: Money?

    public init(type: String, moveId: UUID, entryId: UUID, state: MoveIssueUpdatedState, remedy: String?, amount: Money?) {
        self.type = type
        self.moveId = moveId
        self.entryId = entryId
        self.state = state
        self.remedy = remedy
        self.amount = amount
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case entryId
        case state
        case remedy
        case amount
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        let entryIdString = try container.decode(String.self, forKey: .entryId)
        guard let entryIdValue = UUID(uuidString: entryIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .entryId, in: container, debugDescription: "Invalid UUID string for entryId")
        }
        self.entryId = entryIdValue
        self.state = try container.decode(MoveIssueUpdatedState.self, forKey: .state)
        self.remedy = try container.decodeIfPresent(String.self, forKey: .remedy)
        self.amount = try container.decodeIfPresent(Money.self, forKey: .amount)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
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
