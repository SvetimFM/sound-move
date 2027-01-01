// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleCost.schema.json

import Foundation

/// Current working option. Linked amounts belong to the records that describe them, never to a new payment.
public struct SeattleCost: Codable, Hashable, Sendable {
    /// Unique identity within this portable file.
    public let id: UUID
    /// Household-reported time to millisecond precision.
    public let occurredAt: Date
    /// The most recent version of this worksheet.
    public let sheet: MoveCostSheet
    /// Move changes since the last review. A new session always requires a fresh review before comparing.
    public let changed: [SeattleCostChanged]

    public init(id: UUID, occurredAt: Date, sheet: MoveCostSheet, changed: [SeattleCostChanged]) {
        self.id = id
        self.occurredAt = occurredAt
        self.sheet = sheet
        self.changed = changed
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case sheet
        case changed
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        self.sheet = try container.decode(MoveCostSheet.self, forKey: .sheet)
        self.changed = try container.decode([SeattleCostChanged].self, forKey: .changed)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(sheet, forKey: .sheet)
        try container.encode(changed, forKey: .changed)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.sheet
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/sheet")
            }
        }
        do {
            let v0 = self.changed
            if v0.count > 3 {
                throw ValidationError(pointer: "/changed", keyword: "maxItems", message: "expected at most 3 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/changed", keyword: "uniqueItems", message: "items must be unique")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/changed" + "/\(i1)")
                    }
                }
            }
        }
    }
}
