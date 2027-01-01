// GENERATED FILE - do not edit.
// Source: schemas/events/MoveConditionRecorded.schema.json

import Foundation

/// A user observation of an inventory line or box, optionally backed by an independent capture.
public struct MoveConditionRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Item or box id.
    public let subjectId: UUID
    /// Kind of subject.
    public let subject: MoveConditionRecordedSubject
    /// State observed by the user.
    public let status: MoveConditionRecordedStatus
    /// Evidence capture, if recorded.
    public let captureId: UUID?
    /// What was observed.
    public let detail: String?
    /// Active terms when the report was saved. Null for moves with no selected offer.
    public let offerId: UUID?
    /// For a counted inventory group only. Each update gives a complete count at that stage.
    public let tally: PieceTally?

    public init(type: String, moveId: UUID, subjectId: UUID, subject: MoveConditionRecordedSubject, status: MoveConditionRecordedStatus, captureId: UUID?, detail: String?, offerId: UUID?, tally: PieceTally?) {
        self.type = type
        self.moveId = moveId
        self.subjectId = subjectId
        self.subject = subject
        self.status = status
        self.captureId = captureId
        self.detail = detail
        self.offerId = offerId
        self.tally = tally
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case subjectId
        case subject
        case status
        case captureId
        case detail
        case offerId
        case tally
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
        self.subject = try container.decode(MoveConditionRecordedSubject.self, forKey: .subject)
        self.status = try container.decode(MoveConditionRecordedStatus.self, forKey: .status)
        if let captureIdString = try container.decodeIfPresent(String.self, forKey: .captureId) {
            guard let captureIdValue = UUID(uuidString: captureIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .captureId, in: container, debugDescription: "Invalid UUID string for captureId")
            }
            self.captureId = captureIdValue
        } else {
            self.captureId = nil
        }
        self.detail = try container.decodeIfPresent(String.self, forKey: .detail)
        if let offerIdString = try container.decodeIfPresent(String.self, forKey: .offerId) {
            guard let offerIdValue = UUID(uuidString: offerIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .offerId, in: container, debugDescription: "Invalid UUID string for offerId")
            }
            self.offerId = offerIdValue
        } else {
            self.offerId = nil
        }
        self.tally = try container.decodeIfPresent(PieceTally.self, forKey: .tally)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(subjectId.uuidString.lowercased(), forKey: .subjectId)
        try container.encode(subject, forKey: .subject)
        try container.encode(status, forKey: .status)
        try container.encode(captureId?.uuidString.lowercased(), forKey: .captureId)
        try container.encode(detail, forKey: .detail)
        try container.encode(offerId?.uuidString.lowercased(), forKey: .offerId)
        try container.encode(tally, forKey: .tally)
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
        if let v0 = self.tally {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/tally")
            }
        }
    }
}
