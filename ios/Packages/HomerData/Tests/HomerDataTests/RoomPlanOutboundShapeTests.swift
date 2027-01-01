import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// Security review fix round 1, M1: the brief's privacy deliverable promises "A test asserts the
/// outbound payload's shape" - only dimensions, counts and categories leave the device, never a
/// mesh, a transform, an identifier or anything else RoomPlan or a future schema change might add.
/// Before this test, that guarantee rested entirely on every RoomPlan schema's own
/// `additionalProperties: false` plus the mirror's own field list, with nothing that actually
/// fails if either one regresses - this encodes a real `PreparedInventoryInput` end to end
/// (`CapturedRoomMirror` -> `RoomPlanSummaryMapper` -> `InventoryImagePrep.prepareInput`, exactly
/// the path `AppEnvironment.findItems` uses) and asserts the *exact* key set at every level of
/// what actually gets serialized, plus that every leaf is a number or a known enum member.
///
/// A "large room" fixture (every surface kind, more than one object, non-null dimensions) rather
/// than a minimal one - the empty-room case (`dimensions: null`, no surfaces or objects) proves
/// nothing about the shape of a surface or an object, since it would have none of either.
private func largeRoomMirror() -> CapturedRoomMirror {
    CapturedRoomMirror(
        floor: .init(widthM: 5.5, lengthM: 4.2),
        surfaces: [
            .init(kind: .wall, widthM: 5.5, heightM: 2.6),
            .init(kind: .wall, widthM: 4.2, heightM: 2.7),
            .init(kind: .door, widthM: 0.9, heightM: 2.0),
            .init(kind: .window, widthM: 1.2, heightM: 1.1),
            .init(kind: .opening, widthM: 1.5, heightM: 2.1),
        ],
        objects: [
            .init(category: "sofa", widthM: 2.1, lengthM: 0.9, heightM: 0.85, confidence: .high),
            .init(category: "television", widthM: 1.2, lengthM: 0.1, heightM: 0.7, confidence: .medium),
            .init(category: "storage", widthM: 0.8, lengthM: 0.4, heightM: 1.8, confidence: .low),
        ],
    )
}

private let knownSurfaceKinds: Set<String> = ["wall", "door", "window", "opening"]
private let knownObjectCategories: Set<String> = [
    "storage", "refrigerator", "stove", "bed", "sink", "washer_dryer", "toilet", "bathtub", "oven",
    "dishwasher", "table", "sofa", "chair", "fireplace", "television", "stairs", "other",
]
private let knownObjectConfidences: Set<String> = ["low", "medium", "high"]

@Test func outboundRoomPlanSummaryHasExactlyTheKeysTheBriefPromisesAtEveryLevel() throws {
    let summary = RoomPlanSummaryMapper.summary(from: largeRoomMirror())
    let prepared = try InventoryImagePrep.prepareInput(roomKind: .living, plaintextImages: [], roomPlanSummary: summary)

    let encoded = try JSONEncoder().encode(prepared.value)
    let json = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    let roomPlanSummaryJSON = try #require(json["roomPlanSummary"] as? [String: Any])

    // Top level: exactly {dimensions, surfaces, objects} - never a bare transform, position or
    // identifier bolted on beside them.
    #expect(Set(roomPlanSummaryJSON.keys) == ["dimensions", "surfaces", "objects"])

    let dimensionsJSON = try #require(roomPlanSummaryJSON["dimensions"] as? [String: Any])
    #expect(Set(dimensionsJSON.keys) == ["widthFt", "lengthFt", "wallHeightFt"])
    for key in ["widthFt", "lengthFt", "wallHeightFt"] {
        #expect(dimensionsJSON[key] is NSNumber, "dimensions.\(key) must be a number")
    }

    let surfacesJSON = try #require(roomPlanSummaryJSON["surfaces"] as? [[String: Any]])
    #expect(surfacesJSON.count == 5)
    for surfaceJSON in surfacesJSON {
        #expect(Set(surfaceJSON.keys) == ["kind", "widthFt", "heightFt"])
        let kind = try #require(surfaceJSON["kind"] as? String)
        #expect(knownSurfaceKinds.contains(kind), "unexpected surface kind \(kind)")
        #expect(surfaceJSON["widthFt"] is NSNumber)
        #expect(surfaceJSON["heightFt"] is NSNumber)
    }

    let objectsJSON = try #require(roomPlanSummaryJSON["objects"] as? [[String: Any]])
    #expect(objectsJSON.count == 3)
    for objectJSON in objectsJSON {
        #expect(Set(objectJSON.keys) == ["category", "widthFt", "lengthFt", "heightFt", "confidence"])
        let category = try #require(objectJSON["category"] as? String)
        #expect(knownObjectCategories.contains(category), "unexpected object category \(category)")
        let confidence = try #require(objectJSON["confidence"] as? String)
        #expect(knownObjectConfidences.contains(confidence), "unexpected object confidence \(confidence)")
        #expect(objectJSON["widthFt"] is NSNumber)
        #expect(objectJSON["lengthFt"] is NSNumber)
        #expect(objectJSON["heightFt"] is NSNumber)
    }
}

/// The empty-room case, the other direction: a scan with no floor, surfaces or objects still
/// encodes exactly the three top-level keys, with `dimensions` as JSON `null` - never an absent
/// key (schemas/README.md rule 5: "optional values are nullable, not absent").
@Test func outboundRoomPlanSummaryKeepsDimensionsAsAnExplicitNullWhenTheScanFoundNoFloor() throws {
    let mirror = CapturedRoomMirror(floor: nil, surfaces: [], objects: [])
    let summary = RoomPlanSummaryMapper.summary(from: mirror)
    let prepared = try InventoryImagePrep.prepareInput(roomKind: .living, plaintextImages: [], roomPlanSummary: summary)

    let encoded = try JSONEncoder().encode(prepared.value)
    let json = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    let roomPlanSummaryJSON = try #require(json["roomPlanSummary"] as? [String: Any])

    #expect(Set(roomPlanSummaryJSON.keys) == ["dimensions", "surfaces", "objects"])
    #expect(roomPlanSummaryJSON["dimensions"] is NSNull)
    #expect((roomPlanSummaryJSON["surfaces"] as? [[String: Any]])?.isEmpty == true)
    #expect((roomPlanSummaryJSON["objects"] as? [[String: Any]])?.isEmpty == true)
}
