// GENERATED FILE - do not edit.
// Source: schemas/events/ObservationRecorded.schema.json

import Foundation

/// One or more items were seen in one capture, at a custody point in the move (docs/architecture/domain-model.md Observation; docs/briefs/phase-1c-inventory-review.md). Recorded on the capture's own stream - the capture is what was observed - with `itemIds` as the cross-reference, the same way `CaptureAdded.roomId` references the household stream's room by id. Grouping every item confirmed from the same photo into one event (rather than one per item) avoids repeating "this photo was taken at this time" once per item.
public struct ObservationRecorded: Codable, Hashable, Sendable {
    /// Discriminator; always "observation.recorded".
    public let type: String
    /// The items seen in this capture, confirmed together in one review action.
    public let itemIds: [UUID]
    /// The capture (photo) these items were seen in - and this event's own stream id.
    public let captureId: UUID
    /// Where in the move this observation was made. Always "survey" for an inventory-review observation in this phase; the same event shape is reused at later custody points (pickup, delivery, ...) in later phases.
    public let custodyPoint: CustodyPoint
    /// When the underlying photo was taken, from the device's own clock - the same value as the capture's own `CaptureAdded.takenAt`.
    public let takenAt: Date

    public init(type: String, itemIds: [UUID], captureId: UUID, custodyPoint: CustodyPoint, takenAt: Date) {
        self.type = type
        self.itemIds = itemIds
        self.captureId = captureId
        self.custodyPoint = custodyPoint
        self.takenAt = takenAt
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case itemIds
        case captureId
        case custodyPoint
        case takenAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.itemIds = try container.decode([UUID].self, forKey: .itemIds)
        let captureIdString = try container.decode(String.self, forKey: .captureId)
        guard let captureIdValue = UUID(uuidString: captureIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .captureId, in: container, debugDescription: "Invalid UUID string for captureId")
        }
        self.captureId = captureIdValue
        self.custodyPoint = try container.decode(CustodyPoint.self, forKey: .custodyPoint)
        self.takenAt = try container.decode(Date.self, forKey: .takenAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(itemIds.map { value0 in value0.uuidString.lowercased() }, forKey: .itemIds)
        try container.encode(captureId.uuidString.lowercased(), forKey: .captureId)
        try container.encode(custodyPoint, forKey: .custodyPoint)
        try container.encode(takenAt, forKey: .takenAt)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.itemIds
            if v0.count < 1 {
                throw ValidationError(pointer: "/itemIds", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 500 {
                throw ValidationError(pointer: "/itemIds", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.custodyPoint
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/custodyPoint")
            }
        }
    }
}
