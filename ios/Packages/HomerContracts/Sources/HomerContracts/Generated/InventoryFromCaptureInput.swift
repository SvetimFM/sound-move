// GENERATED FILE - do not edit.
// Source: schemas/ai/InventoryFromCaptureInput.schema.json

import Foundation

/// The input to the inventory_from_capture task: photos of a single room, turned into candidate inventory items.
public struct InventoryFromCaptureInput: Codable, Hashable, Sendable {
    /// The kind of room these photos show.
    public let roomKind: RoomKind
    /// The room's photos, 1 to 10 of them. Every candidate item's `seenInImageIndex` must refer to one of these images' `index` values.
    public let images: [InventoryFromCaptureImage]
    /// A structured summary of an on-device RoomPlan scan of this room, when one is available: dimensions, walls/doors/windows/openings and measured objects. RoomPlan has already measured every object it lists here, so identify only what these objects don't cover - never re-report one of them. Null when no scan was taken.
    public let roomPlanSummary: RoomPlanSummary?

    public init(roomKind: RoomKind, images: [InventoryFromCaptureImage], roomPlanSummary: RoomPlanSummary?) {
        self.roomKind = roomKind
        self.images = images
        self.roomPlanSummary = roomPlanSummary
    }

    private enum CodingKeys: String, CodingKey {
        case roomKind
        case images
        case roomPlanSummary
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.roomKind = try container.decode(RoomKind.self, forKey: .roomKind)
        self.images = try container.decode([InventoryFromCaptureImage].self, forKey: .images)
        self.roomPlanSummary = try container.decodeIfPresent(RoomPlanSummary.self, forKey: .roomPlanSummary)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(roomKind, forKey: .roomKind)
        try container.encode(images, forKey: .images)
        try container.encode(roomPlanSummary, forKey: .roomPlanSummary)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.roomKind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/roomKind")
            }
        }
        do {
            let v0 = self.images
            if v0.count < 1 {
                throw ValidationError(pointer: "/images", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 10 {
                throw ValidationError(pointer: "/images", keyword: "maxItems", message: "expected at most 10 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/images" + "/\(i1)")
                    }
                }
            }
        }
        if let v0 = self.roomPlanSummary {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/roomPlanSummary")
            }
        }
    }
}
