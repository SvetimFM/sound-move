// GENERATED FILE - do not edit.
// Source: schemas/events/MoveShiftRecorded.schema.json

import Foundation

/// A reviewed snapshot of one crew log. Each correction or resolution has its own stream.
public struct MoveShiftRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// First stream of this log, null for the first version.
    public let seriesId: UUID?
    /// All current versions the household reviewed for this edit.
    public let previousIds: [UUID]
    /// Current state of this log.
    public let shift: CrewShift

    public init(type: String, moveId: UUID, seriesId: UUID?, previousIds: [UUID], shift: CrewShift) {
        self.type = type
        self.moveId = moveId
        self.seriesId = seriesId
        self.previousIds = previousIds
        self.shift = shift
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case seriesId
        case previousIds
        case shift
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        if let seriesIdString = try container.decodeIfPresent(String.self, forKey: .seriesId) {
            guard let seriesIdValue = UUID(uuidString: seriesIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .seriesId, in: container, debugDescription: "Invalid UUID string for seriesId")
            }
            self.seriesId = seriesIdValue
        } else {
            self.seriesId = nil
        }
        self.previousIds = try container.decode([UUID].self, forKey: .previousIds)
        self.shift = try container.decode(CrewShift.self, forKey: .shift)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(seriesId?.uuidString.lowercased(), forKey: .seriesId)
        try container.encode(previousIds.map { value0 in value0.uuidString.lowercased() }, forKey: .previousIds)
        try container.encode(shift, forKey: .shift)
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
            let v0 = self.shift
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/shift")
            }
        }
    }
}
