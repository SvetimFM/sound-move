// GENERATED FILE - do not edit.
// Source: schemas/events/MoveHomeServiceRecorded.schema.json

import Foundation

/// A resident-reported service or repair of an item at home. Distinct from moving expenses, warranty coverage and future appointments.
public struct MoveHomeServiceRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Inventory item at the destination.
    public let itemId: UUID
    /// Home card that existed when the household recorded the work.
    public let cardId: UUID
    /// Logical work record. Independent corrections of the same job retain this ID.
    public let jobId: UUID
    /// All versions of this job the resident reviewed and replaced.
    public let previousIds: [UUID]
    /// What the household reports as completed work.
    public let kind: MoveHomeServiceRecordedKind
    /// Day the work took place, as reported by the household.
    public let performedOn: CalendarDate
    /// Business that performed the work, if known. Keep personal contacts out.
    public let provider: String?
    /// Amount paid for the completed work in USD. A zero reports no charge. Null preserves an unknown cost.
    public let paid: Money?
    /// Private reference for the service paperwork.
    public let receipt: String?
    /// A private description of the completed work, without access or account details.
    public let note: String?

    public init(type: String, moveId: UUID, itemId: UUID, cardId: UUID, jobId: UUID, previousIds: [UUID], kind: MoveHomeServiceRecordedKind, performedOn: CalendarDate, provider: String?, paid: Money?, receipt: String?, note: String?) {
        self.type = type
        self.moveId = moveId
        self.itemId = itemId
        self.cardId = cardId
        self.jobId = jobId
        self.previousIds = previousIds
        self.kind = kind
        self.performedOn = performedOn
        self.provider = provider
        self.paid = paid
        self.receipt = receipt
        self.note = note
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case itemId
        case cardId
        case jobId
        case previousIds
        case kind
        case performedOn
        case provider
        case paid
        case receipt
        case note
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        let itemIdString = try container.decode(String.self, forKey: .itemId)
        guard let itemIdValue = UUID(uuidString: itemIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .itemId, in: container, debugDescription: "Invalid UUID string for itemId")
        }
        self.itemId = itemIdValue
        let cardIdString = try container.decode(String.self, forKey: .cardId)
        guard let cardIdValue = UUID(uuidString: cardIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .cardId, in: container, debugDescription: "Invalid UUID string for cardId")
        }
        self.cardId = cardIdValue
        let jobIdString = try container.decode(String.self, forKey: .jobId)
        guard let jobIdValue = UUID(uuidString: jobIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .jobId, in: container, debugDescription: "Invalid UUID string for jobId")
        }
        self.jobId = jobIdValue
        self.previousIds = try container.decode([UUID].self, forKey: .previousIds)
        self.kind = try container.decode(MoveHomeServiceRecordedKind.self, forKey: .kind)
        self.performedOn = try container.decode(CalendarDate.self, forKey: .performedOn)
        self.provider = try container.decodeIfPresent(String.self, forKey: .provider)
        self.paid = try container.decodeIfPresent(Money.self, forKey: .paid)
        self.receipt = try container.decodeIfPresent(String.self, forKey: .receipt)
        self.note = try container.decodeIfPresent(String.self, forKey: .note)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(itemId.uuidString.lowercased(), forKey: .itemId)
        try container.encode(cardId.uuidString.lowercased(), forKey: .cardId)
        try container.encode(jobId.uuidString.lowercased(), forKey: .jobId)
        try container.encode(previousIds.map { value0 in value0.uuidString.lowercased() }, forKey: .previousIds)
        try container.encode(kind, forKey: .kind)
        try container.encode(performedOn, forKey: .performedOn)
        try container.encode(provider, forKey: .provider)
        try container.encode(paid, forKey: .paid)
        try container.encode(receipt, forKey: .receipt)
        try container.encode(note, forKey: .note)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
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
            let v0 = self.kind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
        if let v0 = self.provider {
            if v0.count < 1 {
                throw ValidationError(pointer: "/provider", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 160 {
                throw ValidationError(pointer: "/provider", keyword: "maxLength", message: "expected at most 160 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.paid {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/paid")
            }
        }
        if let v0 = self.receipt {
            if v0.count < 1 {
                throw ValidationError(pointer: "/receipt", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 160 {
                throw ValidationError(pointer: "/receipt", keyword: "maxLength", message: "expected at most 160 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.note {
            if v0.count < 1 {
                throw ValidationError(pointer: "/note", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 500 {
                throw ValidationError(pointer: "/note", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
    }
}
