// GENERATED FILE - do not edit.
// Source: schemas/gateway/MoverCheckResponse.schema.json

import Foundation

/// The receipt of one mover check. The app shows it and may keep it in the household's record.
public struct MoverCheckResponse: Codable, Hashable, Sendable {
    /// Identifies this check.
    public let checkId: UUID
    /// Whether this was the made-up mover.
    public let practice: Bool
    /// The federal record. Null when none was looked up or found.
    public let record: MoverRecord?
    /// `found`, `not_found` when FMCSA has no such number, `not_checked` when there was no number to look up, `unavailable` when FMCSA did not answer.
    public let recordStatus: MoverCheckResponseRecordStatus
    /// Flags whose passage was verified to be in the paperwork.
    public let flags: [MoverFlag]
    /// Every step the helper asked for, in order, allowed or not.
    public let steps: [MoverStepResult]
    /// The model that read the paperwork, for the receipt.
    public let readBy: String
    /// Whether a blocked step was serious enough that Homer's operator was alerted.
    public let alerted: Bool
    /// When the check ran.
    public let checkedAt: Date
    /// Every model attempt made for this check.
    public let attempts: [GatewayAttempt]

    public init(checkId: UUID, practice: Bool, record: MoverRecord?, recordStatus: MoverCheckResponseRecordStatus, flags: [MoverFlag], steps: [MoverStepResult], readBy: String, alerted: Bool, checkedAt: Date, attempts: [GatewayAttempt]) {
        self.checkId = checkId
        self.practice = practice
        self.record = record
        self.recordStatus = recordStatus
        self.flags = flags
        self.steps = steps
        self.readBy = readBy
        self.alerted = alerted
        self.checkedAt = checkedAt
        self.attempts = attempts
    }

    private enum CodingKeys: String, CodingKey {
        case checkId
        case practice
        case record
        case recordStatus
        case flags
        case steps
        case readBy
        case alerted
        case checkedAt
        case attempts
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let checkIdString = try container.decode(String.self, forKey: .checkId)
        guard let checkIdValue = UUID(uuidString: checkIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .checkId, in: container, debugDescription: "Invalid UUID string for checkId")
        }
        self.checkId = checkIdValue
        self.practice = try container.decode(Bool.self, forKey: .practice)
        self.record = try container.decodeIfPresent(MoverRecord.self, forKey: .record)
        self.recordStatus = try container.decode(MoverCheckResponseRecordStatus.self, forKey: .recordStatus)
        self.flags = try container.decode([MoverFlag].self, forKey: .flags)
        self.steps = try container.decode([MoverStepResult].self, forKey: .steps)
        self.readBy = try container.decode(String.self, forKey: .readBy)
        self.alerted = try container.decode(Bool.self, forKey: .alerted)
        self.checkedAt = try container.decode(Date.self, forKey: .checkedAt)
        self.attempts = try container.decode([GatewayAttempt].self, forKey: .attempts)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(checkId.uuidString.lowercased(), forKey: .checkId)
        try container.encode(practice, forKey: .practice)
        try container.encode(record, forKey: .record)
        try container.encode(recordStatus, forKey: .recordStatus)
        try container.encode(flags, forKey: .flags)
        try container.encode(steps, forKey: .steps)
        try container.encode(readBy, forKey: .readBy)
        try container.encode(alerted, forKey: .alerted)
        try container.encode(checkedAt, forKey: .checkedAt)
        try container.encode(attempts, forKey: .attempts)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.record {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/record")
            }
        }
        do {
            let v0 = self.recordStatus
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/recordStatus")
            }
        }
        do {
            let v0 = self.flags
            if v0.count > 12 {
                throw ValidationError(pointer: "/flags", keyword: "maxItems", message: "expected at most 12 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/flags" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.steps
            if v0.count > 9 {
                throw ValidationError(pointer: "/steps", keyword: "maxItems", message: "expected at most 9 item(s), got \(v0.count)")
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
            let v0 = self.readBy
            if v0.count < 1 {
                throw ValidationError(pointer: "/readBy", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 120 {
                throw ValidationError(pointer: "/readBy", keyword: "maxLength", message: "expected at most 120 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.attempts
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/attempts" + "/\(i1)")
                    }
                }
            }
        }
    }
}
