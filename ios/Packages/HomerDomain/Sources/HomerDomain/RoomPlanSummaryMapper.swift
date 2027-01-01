import Foundation
import HomerContracts

/// Maps a `CapturedRoomMirror` (the RoomPlan-free mirror of Apple's `CapturedRoom`) into the
/// generated `RoomPlanSummary` contract (docs/briefs/roomplan-1-capture-per-room.md). Pure and
/// fixture-testable: `HomerDomainTests` feeds it JSON-decoded `CapturedRoomMirror` fixtures,
/// never a real RoomPlan scan.
public enum RoomPlanSummaryMapper {
    /// `RoomPlanSummary.surfaces`/`.objects`'s own schema `maxItems` (schemas/common/
    /// RoomPlanSummary.schema.json). Security review fix round 1, L3: truncated to, never just
    /// asserted against - see this type's own doc comment.
    static let maxArrayItems = 64

    /// Security review fix round 1, L3 ("the summary is never validated or clamped before it is
    /// stored or used, so one out-of-range summary disables Find items for that room"): every
    /// numeric field and array here is truncated/clamped to its schema's own bounds, so this
    /// mapper's output always passes `RoomPlanSummary.validate()` by construction - a
    /// pathological scan (an open-plan great room with more than 64 walls, or a unit conversion
    /// that rounds a hair over a `maximum`) degrades to a clamped-but-usable summary instead of
    /// failing the whole scan, or - worse - getting stored unchecked and then breaking every
    /// later "Find items" run for that room once `GatewayClient.send`'s own `validate()` starts
    /// throwing on it.
    public static func summary(from mirror: CapturedRoomMirror) -> RoomPlanSummary {
        RoomPlanSummary(
            dimensions: dimensions(from: mirror),
            surfaces: mirror.surfaces.prefix(maxArrayItems).map(surface),
            objects: mirror.objects.prefix(maxArrayItems).map(object),
        )
    }

    /// `nil` when the scan never produced a floor (the "empty room" case) - never a fabricated
    /// zero-by-zero footprint. `wallHeightFt` is the tallest wall this scan found, or zero when
    /// it found none at all.
    private static func dimensions(from mirror: CapturedRoomMirror) -> RoomPlanDimensions? {
        guard let floor = mirror.floor else { return nil }
        return RoomPlanDimensions(
            widthFt: clampedFeet(floor.widthM, maximum: 200),
            lengthFt: clampedFeet(floor.lengthM, maximum: 200),
            wallHeightFt: representativeWallHeightFt(mirror.surfaces),
        )
    }

    private static func representativeWallHeightFt(_ surfaces: [CapturedRoomMirror.Surface]) -> Double {
        let wallHeightsM = surfaces.filter { $0.kind == .wall }.map(\.heightM)
        guard let tallestM = wallHeightsM.max() else { return 0 }
        return clampedFeet(tallestM, maximum: 60)
    }

    private static func surface(_ surface: CapturedRoomMirror.Surface) -> RoomPlanSurface {
        RoomPlanSurface(
            kind: surfaceKind(surface.kind),
            widthFt: clampedFeet(surface.widthM, maximum: 200),
            heightFt: clampedFeet(surface.heightM, maximum: 60),
        )
    }

    /// Meters -> feet (`RoomPlanUnitConversion`), then clamped to `[0, maximum]` - every
    /// RoomPlan*.schema.json length field's own bounds (`minimum: 0`, a per-field `maximum`).
    /// RoomPlan itself never reports a negative length, but a buggy or adversarial mirror (a
    /// synced capture from a future app version, say) could, and clamping rather than merely
    /// asserting is what keeps this mapper's output always schema-valid by construction.
    ///
    /// Security review fix round 1, L5 (optional minimization): rounded to the nearest 0.1 ft -
    /// a meters-to-feet conversion routinely lands on something like `14.000000000000002` (a
    /// float32-to-double artifact from RoomPlan's own `simd_float3`), which this both cleans up
    /// and shortens in the prompt `formatRoomPlanSummary` (`packages/ai`) renders from it. A
    /// tenth of a foot is far finer than RoomPlan's own measurement error, so nothing meaningful
    /// is lost.
    private static func clampedFeet(_ meters: Double, maximum: Double) -> Double {
        let clamped = min(max(RoomPlanUnitConversion.feet(fromMeters: meters), 0), maximum)
        return (clamped * 10).rounded() / 10
    }

    private static func surfaceKind(_ kind: CapturedRoomMirror.Surface.Kind) -> RoomPlanSurfaceKind {
        switch kind {
        case .wall: return .wall
        case .door: return .door
        case .window: return .window
        case .opening: return .opening
        }
    }

    static func object(_ object: CapturedRoomMirror.Object) -> RoomPlanObject {
        RoomPlanObject(
            category: objectCategory(object.category),
            widthFt: clampedFeet(object.widthM, maximum: 100),
            lengthFt: clampedFeet(object.lengthM, maximum: 100),
            heightFt: clampedFeet(object.heightM, maximum: 100),
            confidence: objectConfidence(object.confidence),
        )
    }

    /// Every RoomPlan object category this app version knows by name, mapped explicitly -
    /// anything else (a typo, a category a future RoomPlan SDK adds that this app predates) maps
    /// to `.other` here, directly, rather than falling through to `RoomPlanObjectCategory`'s own
    /// `.unrecognized(String)` decoding fallback. `.unrecognized` is never a value this mapper
    /// produces: it would fail `RoomPlanObjectCategory.validate()`, and an unknown category is
    /// exactly the case this mapping exists to absorb gracefully, not to reject the whole scan
    /// over (docs/briefs/roomplan-1-capture-per-room.md exit criterion: "unknown categories").
    private static func objectCategory(_ rawCategory: String) -> RoomPlanObjectCategory {
        switch rawCategory {
        case "storage": return .storage
        case "refrigerator": return .refrigerator
        case "stove": return .stove
        case "bed": return .bed
        case "sink": return .sink
        case "washer_dryer": return .washerDryer
        case "toilet": return .toilet
        case "bathtub": return .bathtub
        case "oven": return .oven
        case "dishwasher": return .dishwasher
        case "table": return .table
        case "sofa": return .sofa
        case "chair": return .chair
        case "fireplace": return .fireplace
        case "television": return .television
        case "stairs": return .stairs
        default: return .other
        }
    }

    private static func objectConfidence(_ confidence: CapturedRoomMirror.Object.Confidence) -> RoomPlanObjectConfidence {
        switch confidence {
        case .low: return .low
        case .medium: return .medium
        case .high: return .high
        }
    }
}
