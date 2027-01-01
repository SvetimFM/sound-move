// GENERATED FILE - do not edit.
// Source: schemas/events/MoveReleaseRecorded.schema.json

import Foundation

/// Resident's report about release of a shipment.
public struct MoveReleaseRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// The reviewed, non-proposed offer version, when chosen.
    public let offerId: UUID?
    /// Initial account of the delivery problem.
    public let report: ReleaseReport

    public init(type: String, moveId: UUID, offerId: UUID?, report: ReleaseReport) {
        self.type = type
        self.moveId = moveId
        self.offerId = offerId
        self.report = report
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case offerId
        case report
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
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
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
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
