// GENERATED FILE - do not edit.
// Source: schemas/events/MoveMoneyRecorded.schema.json

import Foundation

/// A requested charge, an actual transfer or a separate expense. Amounts are positive.
public struct MoveMoneyRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Effect on the ledger.
    public let kind: MoveMoneyRecordedKind
    /// Amount in cents.
    public let amount: Money
    /// What the request or transfer was for.
    public let reason: String
    /// Applicable agreement or estimate at the time.
    public let offerId: UUID?

    public init(type: String, moveId: UUID, kind: MoveMoneyRecordedKind, amount: Money, reason: String, offerId: UUID?) {
        self.type = type
        self.moveId = moveId
        self.kind = kind
        self.amount = amount
        self.reason = reason
        self.offerId = offerId
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case kind
        case amount
        case reason
        case offerId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        self.kind = try container.decode(MoveMoneyRecordedKind.self, forKey: .kind)
        self.amount = try container.decode(Money.self, forKey: .amount)
        self.reason = try container.decode(String.self, forKey: .reason)
        if let offerIdString = try container.decodeIfPresent(String.self, forKey: .offerId) {
            guard let offerIdValue = UUID(uuidString: offerIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .offerId, in: container, debugDescription: "Invalid UUID string for offerId")
            }
            self.offerId = offerIdValue
        } else {
            self.offerId = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(kind, forKey: .kind)
        try container.encode(amount, forKey: .amount)
        try container.encode(reason, forKey: .reason)
        try container.encode(offerId?.uuidString.lowercased(), forKey: .offerId)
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
            let v0 = self.amount
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/amount")
            }
        }
        do {
            let v0 = self.reason
            if v0.count < 1 {
                throw ValidationError(pointer: "/reason", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 300 {
                throw ValidationError(pointer: "/reason", keyword: "maxLength", message: "expected at most 300 character(s), got \(v0.count)")
            }
        }
    }
}
