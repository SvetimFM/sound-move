// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleRelease.schema.json

import Foundation

/// One delivery problem in the portable guide.
public struct SeattleRelease: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// The reviewed, non-proposed offer version, when chosen.
    public let offerId: UUID?
    /// Initial account of the delivery problem.
    public let report: ReleaseReport

    public init(id: UUID, occurredAt: Date, offerId: UUID?, report: ReleaseReport) {
        self.id = id
        self.occurredAt = occurredAt
        self.offerId = offerId
        self.report = report
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case offerId
        case report
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        if let offerIdString = try container.decodeIfPresent(String.self, forKey: .offerId) {
            guard let offerIdValue = UUID(uuidString: offerIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .offerId, in: container, debugDescription: "Invalid UUID string for offerId")
            }
            self.offerId = offerIdValue
        } else {
            self.offerId = nil
        }
        self.report = try container.decode(ReleaseReport.self, forKey: .report)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(offerId?.uuidString.lowercased(), forKey: .offerId)
        try container.encode(report, forKey: .report)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.report
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/report")
            }
        }
    }
}
