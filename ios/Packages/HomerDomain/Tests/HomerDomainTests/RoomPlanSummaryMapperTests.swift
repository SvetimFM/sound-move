import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

/// Fixture -> summary mapping (docs/briefs/roomplan-1-capture-per-room.md exit criteria: "empty
/// rooms, unknown categories and a large room") plus unit conversion, all against JSON-decoded
/// `CapturedRoomMirror` fixtures - never a real RoomPlan scan, which `swift test` cannot produce
/// (no RoomPlan on macOS).
struct RoomPlanSummaryMapperTests {
    @Test func mapsALivingRoomsFloorWallsOpeningsAndObjects() throws {
        let mirror = try CapturedRoomMirrorFixtures.load("living-room.json")
        let summary = RoomPlanSummaryMapper.summary(from: mirror)

        let dimensions = try #require(summary.dimensions)
        #expect(abs(dimensions.widthFt - 14.0) < 0.01)
        #expect(abs(dimensions.lengthFt - 11.5) < 0.01)
        #expect(abs(dimensions.wallHeightFt - 8.0) < 0.01)

        #expect(summary.surfaces.count == 4)
        #expect(summary.surfaces.filter { $0.kind == .wall }.count == 2)
        #expect(summary.surfaces.filter { $0.kind == .window }.count == 1)
        #expect(summary.surfaces.filter { $0.kind == .door }.count == 1)

        #expect(summary.objects.count == 2)
        let sofa = try #require(summary.objects.first { $0.category == .sofa })
        #expect(sofa.confidence == .high)
        #expect(abs(sofa.widthFt - RoomPlanUnitConversion.feet(fromMeters: 2.1946)) < 0.001)
        let table = try #require(summary.objects.first { $0.category == .table })
        #expect(table.confidence == .medium)
    }

    // Exit criterion: "empty rooms" - no floor, no surfaces, no objects.
    @Test func anEmptyRoomHasNilDimensionsAndNoSurfacesOrObjects() throws {
        let mirror = try CapturedRoomMirrorFixtures.load("empty-room.json")
        let summary = RoomPlanSummaryMapper.summary(from: mirror)

        #expect(summary.dimensions == nil)
        #expect(summary.surfaces.isEmpty)
        #expect(summary.objects.isEmpty)
    }

    // Exit criterion: "unknown categories" - a RoomPlan object category this app version does
    // not know by name maps to .other, never to RoomPlanObjectCategory's own `.unrecognized`
    // decoding fallback (which would fail `validate()`).
    @Test func anUnrecognizedObjectCategoryMapsToOtherRatherThanFailing() throws {
        let mirror = try CapturedRoomMirrorFixtures.load("unknown-category.json")
        let summary = RoomPlanSummaryMapper.summary(from: mirror)

        #expect(summary.objects.count == 1)
        #expect(summary.objects[0].category == .other)
        #expect(throws: Never.self) { try summary.objects[0].category.validate() }
    }

    // Exit criterion: "a large room" - many walls/objects, and the tallest wall wins for
    // wallHeightFt even when it isn't the first or the last in the list.
    @Test func aLargeRoomMapsEveryWallAndObjectAndPicksTheTallestWallHeight() throws {
        let mirror = try CapturedRoomMirrorFixtures.load("large-room.json")
        let summary = RoomPlanSummaryMapper.summary(from: mirror)

        let dimensions = try #require(summary.dimensions)
        #expect(abs(dimensions.widthFt - 40.0) < 0.01)
        #expect(abs(dimensions.lengthFt - 60.0) < 0.01)
        // The middle wall (3.6576m = 12ft) is tallest, ahead of the first (10ft) and last (9ft).
        #expect(abs(dimensions.wallHeightFt - 12.0) < 0.01)

        #expect(summary.surfaces.count == 4)
        #expect(summary.objects.count == 6)
        // Two chairs stay two separate objects - RoomPlan reports one measurement per physical
        // object, never counted groups the way a model's `quantity` does.
        #expect(summary.objects.filter { $0.category == .chair }.count == 2)
    }

    @Test func noWallsLeavesWallHeightAtZeroRatherThanCrashing() throws {
        let mirror = CapturedRoomMirror(
            floor: CapturedRoomMirror.Floor(widthM: 3, lengthM: 3),
            surfaces: [CapturedRoomMirror.Surface(kind: .opening, widthM: 1, heightM: 2)],
            objects: [],
        )
        let summary = RoomPlanSummaryMapper.summary(from: mirror)
        #expect(summary.dimensions?.wallHeightFt == 0)
    }

    // --- Security review fix round 1, L3: truncation and clamping to schema bounds ------------

    /// `RoomPlanSummary.surfaces`/`.objects`'s own `maxItems: 64` - a mirror with more than that
    /// (an open-plan great room RoomPlan scanned wall by wall) is truncated, not rejected, so the
    /// resulting summary still passes `validate()` and still stores most of what the scan found.
    @Test func moreThanSixtyFourSurfacesAndObjectsAreTruncatedToTheSchemasMaximum() throws {
        let surfaces = (0..<100).map { _ in CapturedRoomMirror.Surface(kind: .wall, widthM: 3, heightM: 2.4) }
        let objects = (0..<100).map { _ in CapturedRoomMirror.Object(category: "sofa", widthM: 2, lengthM: 1, heightM: 1, confidence: .high) }
        let mirror = CapturedRoomMirror(floor: CapturedRoomMirror.Floor(widthM: 5, lengthM: 5), surfaces: surfaces, objects: objects)

        let summary = RoomPlanSummaryMapper.summary(from: mirror)

        #expect(summary.surfaces.count == 64)
        #expect(summary.objects.count == 64)
        try summary.validate()
    }

    /// A length RoomPlan reports in meters that converts to feet over a field's own schema
    /// `maximum` (an implausibly large open-plan room, or simply a unit-conversion edge case) is
    /// clamped down to that maximum, never passed through as-is - the whole point being that
    /// `summary(from:)`'s output always passes `validate()`, by construction, regardless of what
    /// the mirror reports.
    @Test func outOfRangeLengthsAreClampedToEachFieldsOwnSchemaMaximum() throws {
        let hugeMeters = 1000.0 // feet(1000m) ~= 3281ft, over every length field's own maximum.
        let mirror = CapturedRoomMirror(
            floor: CapturedRoomMirror.Floor(widthM: hugeMeters, lengthM: hugeMeters),
            surfaces: [CapturedRoomMirror.Surface(kind: .wall, widthM: hugeMeters, heightM: hugeMeters)],
            objects: [CapturedRoomMirror.Object(category: "sofa", widthM: hugeMeters, lengthM: hugeMeters, heightM: hugeMeters, confidence: .high)],
        )

        let summary = RoomPlanSummaryMapper.summary(from: mirror)

        let dimensions = try #require(summary.dimensions)
        #expect(dimensions.widthFt == 200) // RoomPlanDimensions.widthFt's own maximum
        #expect(dimensions.lengthFt == 200)
        #expect(dimensions.wallHeightFt == 60) // RoomPlanDimensions.wallHeightFt's own maximum

        let surface = try #require(summary.surfaces.first)
        #expect(surface.widthFt == 200) // RoomPlanSurface.widthFt's own maximum
        #expect(surface.heightFt == 60) // RoomPlanSurface.heightFt's own maximum

        let object = try #require(summary.objects.first)
        #expect(object.widthFt == 100) // RoomPlanObject.*Ft's own maximum
        #expect(object.lengthFt == 100)
        #expect(object.heightFt == 100)

        try summary.validate()
    }

    /// RoomPlan itself never reports a negative length, but clamping (not merely asserting
    /// `>= 0`) is what makes this mapper's output schema-valid *by construction* regardless of
    /// what a mirror reports - this proves the lower bound, the same way the test above proves
    /// the upper one.
    @Test func aNegativeLengthClampsToZeroRatherThanFailingValidation() throws {
        let mirror = CapturedRoomMirror(
            floor: CapturedRoomMirror.Floor(widthM: -5, lengthM: 5),
            surfaces: [],
            objects: [],
        )
        let summary = RoomPlanSummaryMapper.summary(from: mirror)
        #expect(summary.dimensions?.widthFt == 0)
        try summary.validate()
    }
}

/// Exit criterion: "unit conversion" - `RoomPlanUnitConversion` is the one place a meters value
/// becomes feet anywhere in this mapping (docs/briefs/roomplan-1-capture-per-room.md: "define the
/// conversion once").
struct RoomPlanUnitConversionTests {
    @Test func oneFootIsPreciselyPointThreeZeroFourEightMeters() {
        #expect(abs(RoomPlanUnitConversion.feet(fromMeters: 0.3048) - 1.0) < 0.000_001)
    }

    @Test func tenMetersIsAboutThirtyTwoPointEightOneFeet() {
        #expect(abs(RoomPlanUnitConversion.feet(fromMeters: 10) - 32.8083989501) < 0.0001)
    }

    @Test func zeroMetersIsZeroFeet() {
        #expect(RoomPlanUnitConversion.feet(fromMeters: 0) == 0)
    }
}
