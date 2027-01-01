// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleObservation.schema.json

import Foundation

/// Pickup or delivery observation for one numbered piece.
public struct SeattleObservation: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// Item or box id.
    public let subjectId: UUID
    /// State observed by the user.
    public let status: SeattleObservationStatus
    /// What was observed.
    public let detail: String?
    /// Active terms when the report was saved. Null for moves with no selected offer.
    public let offerId: UUID?

    public init(id: UUID, occurredAt: Date, subjectId: UUID, status: SeattleObservationStatus, detail: String?, offerId: UUID?) {
        self.id = id
        self.occurredAt = occurredAt
        self.subjectId = subjectId
        self.status = status
        self.detail = detail
        self.offerId = offerId
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case subjectId
        case status
        case detail
        case offerId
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
        self.status = try container.decode(SeattleObservationStatus.self, forKey: .status)
        self.detail = try container.decodeIfPresent(String.self, forKey: .detail)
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
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(subjectId.uuidString.lowercased(), forKey: .subjectId)
        try container.encode(status, forKey: .status)
        try container.encode(detail, forKey: .detail)
        try container.encode(offerId?.uuidString.lowercased(), forKey: .offerId)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.status
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/status")
            }
        }
        if let v0 = self.detail {
            if v0.count < 1 {
                throw ValidationError(pointer: "/detail", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 400 {
                throw ValidationError(pointer: "/detail", keyword: "maxLength", message: "expected at most 400 character(s), got \(v0.count)")
            }
        }
    }
}
