// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleCount.schema.json

import Foundation

/// Exact custody counts for a grouped line at pickup or delivery.
public struct SeattleCount: Codable, Hashable, Sendable {
    /// Observation in this file.
    public let conditionId: UUID
    /// Which end of the move was observed.
    public let point: SeattleCountPoint
    /// Numbers for that observation only.
    public let tally: PieceTally

    public init(conditionId: UUID, point: SeattleCountPoint, tally: PieceTally) {
        self.conditionId = conditionId
        self.point = point
        self.tally = tally
    }

    private enum CodingKeys: String, CodingKey {
        case conditionId
        case point
        case tally
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let conditionIdString = try container.decode(String.self, forKey: .conditionId)
        guard let conditionIdValue = UUID(uuidString: conditionIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .conditionId, in: container, debugDescription: "Invalid UUID string for conditionId")
        }
        self.conditionId = conditionIdValue
        self.point = try container.decode(SeattleCountPoint.self, forKey: .point)
        self.tally = try container.decode(PieceTally.self, forKey: .tally)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(conditionId.uuidString.lowercased(), forKey: .conditionId)
        try container.encode(point, forKey: .point)
        try container.encode(tally, forKey: .tally)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.point
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/point")
            }
        }
        do {
            let v0 = self.tally
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/tally")
            }
        }
    }
}
