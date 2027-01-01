import Foundation
import HomerContracts

/// Room and move totals as range sums (docs/briefs/phase-1c-inventory-review.md deliverable 3:
/// "Room and move totals as range sums (low sum to high sum), shown on the room and on move
/// home... Items with disposition other than 'move' come later; count everything for now").
/// Operates on `ItemProjection` directly, not `InventoryItemSummary` - the latter (1d's own
/// narrower contract, see `ItemProjection.inventorySummary`) has no room or home to scope a sum
/// by, and totals here are always scoped to one room or one home's items.
public struct InventoryVolumeTotal: Hashable, Sendable {
    public let lowCuFt: Double
    public let highCuFt: Double

    public init(lowCuFt: Double, highCuFt: Double) {
        self.lowCuFt = lowCuFt
        self.highCuFt = highCuFt
    }
}

public struct InventoryWeightTotal: Hashable, Sendable {
    public let lowLb: Double
    public let highLb: Double

    public init(lowLb: Double, highLb: Double) {
        self.lowLb = lowLb
        self.highLb = highLb
    }
}

public enum InventoryTotals {
    /// `nil` for an empty list - "Estimated belongings" has nothing to show yet, rather than a
    /// misleading "0-0 ft³".
    public static func totalVolume(_ items: [ItemProjection]) -> InventoryVolumeTotal? {
        volume(ranges: items.compactMap(\.currentVolume), lines: items.count)
    }

    static func volume(ranges: [VolumeRange], lines: Int) -> InventoryVolumeTotal? {
        guard lines > 0, ranges.count == lines else { return nil }
        return InventoryVolumeTotal(
            lowCuFt: InventoryPrecision.sum(ranges.map(\.lowCuFt)),
            highCuFt: InventoryPrecision.sum(ranges.map(\.highCuFt)),
        )
    }

    public static func totalWeight(_ items: [ItemProjection]) -> InventoryWeightTotal? {
        weight(ranges: items.compactMap(\.currentWeight), lines: items.count)
    }

    static func weight(ranges: [WeightRange], lines: Int) -> InventoryWeightTotal? {
        guard lines > 0, ranges.count == lines else { return nil }
        return InventoryWeightTotal(
            lowLb: InventoryPrecision.sum(ranges.map(\.lowLb)),
            highLb: InventoryPrecision.sum(ranges.map(\.highLb)),
        )
    }

    // --- dispositions (docs/briefs/phase-2b-make-everything-fit.md: "The fit and the totals count
    // only what moves") ---------------------------------------------------------------------

    /// Items that will actually move: disposition `.move`, or still `.undecided` - the default
    /// counts as moving until the user says otherwise (docs/glossary.md Manifest).
    public static func movingItems(_ items: [ItemProjection]) -> [ItemProjection] {
        items.filter { $0.disposition == .move || $0.disposition == .undecided }
    }

    /// The complement: items the user has set aside (sell, donate, storage, discard) - what
    /// "this would free ~X-Y ft³" sums on the "Make everything fit" screen.
    public static func setAsideItems(_ items: [ItemProjection]) -> [ItemProjection] {
        items.filter { $0.disposition != .move && $0.disposition != .undecided }
    }
}
