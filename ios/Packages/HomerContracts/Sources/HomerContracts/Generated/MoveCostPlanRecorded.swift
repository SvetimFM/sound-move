// GENERATED FILE - do not edit.
// Source: schemas/events/MoveCostPlanRecorded.schema.json

import Foundation

/// Resident-saved alternative, separate from bookings and the payment ledger. Corrections preserve the previous worksheet and require review of competing versions.
public struct MoveCostPlanRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// First worksheet stream in this option. Null on creation.
    public let seriesId: UUID?
    /// All current worksheet versions reviewed by the household for this revision.
    public let previousIds: [UUID]
    /// Proposed costs and coverage.
    public let sheet: MoveCostSheet
    /// Move inputs used for this version.
    public let reviewed: MoveCostContext

    public init(type: String, moveId: UUID, seriesId: UUID?, previousIds: [UUID], sheet: MoveCostSheet, reviewed: MoveCostContext) {
        self.type = type
        self.moveId = moveId
        self.seriesId = seriesId
        self.previousIds = previousIds
        self.sheet = sheet
        self.reviewed = reviewed
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case seriesId
        case previousIds
        case sheet
        case reviewed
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
        self.sheet = try container.decode(MoveCostSheet.self, forKey: .sheet)
        self.reviewed = try container.decode(MoveCostContext.self, forKey: .reviewed)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(seriesId?.uuidString.lowercased(), forKey: .seriesId)
        try container.encode(previousIds.map { value0 in value0.uuidString.lowercased() }, forKey: .previousIds)
        try container.encode(sheet, forKey: .sheet)
        try container.encode(reviewed, forKey: .reviewed)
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
            let v0 = self.sheet
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/sheet")
            }
        }
        do {
            let v0 = self.reviewed
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/reviewed")
            }
        }
    }
}
