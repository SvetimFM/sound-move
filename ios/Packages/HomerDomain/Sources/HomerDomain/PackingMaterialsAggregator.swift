import Foundation
import HomerContracts

/// One line of the materials checklist screen (docs/briefs/core-2-3-packing.md Core 3: "the sum
/// of the guidance materials and a box-count estimate from moving volume, as ranges. It's a
/// shopping checklist.").
public struct PackingMaterialChecklistEntry: Identifiable, Hashable, Sendable {
    public var id: String { (isVolumeEstimate ? "volume-" : "material-") + name }
    public let isVolumeEstimate: Bool
    public let name: String
    public let lowCount: Int
    public let highCount: Int

    public init(name: String, lowCount: Int, highCount: Int, isVolumeEstimate: Bool = false) {
        self.isVolumeEstimate = isVolumeEstimate
        self.name = name
        self.lowCount = lowCount
        self.highCount = highCount
    }
}

/// Builds the materials checklist: every item's own cached `materials` guidance cards, summed by
/// material name across the whole household, plus the deterministic box-count estimate
/// (`HomeCapacityEstimator.boxCount`) appended as its own line (docs/briefs/core-2-3-packing.md Core 3).
public enum PackingMaterialsAggregator {
    /// Categories that don't go in a box at all - excluded from the volume a box-count estimate
    /// is based on. `.boxes` is also excluded: that category means "already in a counted moving
    /// box" (`InventoryCandidateItem`'s own doc comment), so its volume is already boxed, not
    /// volume still needing a box bought for it.
    private static let nonBoxableCategories: Set<ItemCategory> = [.furniture, .appliance, .boxes]

    /// The household's own boxable moving volume - everything that will actually go inside a box,
    /// summed the same way `InventoryTotals.totalVolume` sums any other item list. `nil` when
    /// there is nothing boxable to estimate from (the same "nothing to show yet" convention
    /// `InventoryTotals` itself uses), rather than a misleading zero-width range.
    public static func boxableVolume(_ items: [ItemProjection]) -> VolumeRange? {
        let boxable = items.filter { !nonBoxableCategories.contains($0.category) }
        guard let total = InventoryTotals.totalVolume(boxable) else { return nil }
        return VolumeRange(lowCuFt: total.lowCuFt, highCuFt: total.highCuFt, confidence: 0.5, method: "category_sum")
    }

    /// `guidanceActions` is every cached packing_guidance card across every item the household
    /// has guidance for, flattened into one list (callers gather these from
    /// `PackingGuidanceCacheEntry.actions` across items) - only `materials` cards contribute here;
    /// every other card type belongs on its own item's "How to pack this" card, not the shared
    /// checklist. Materials are summed by exact name match: the model is instructed toward a
    /// small, consistent vocabulary ("Medium boxes", "Bubble wrap", ...), and merging by name is
    /// what turns five items each asking for "packing paper" into one checklist line instead of
    /// five. `movingItems` is the household's moving inventory (`InventoryTotals.movingItems`),
    /// used only for the box-count estimate appended at the end.
    public static func checklist(guidanceActions: [GuidanceCard], movingItems: [ItemProjection]) -> [PackingMaterialChecklistEntry] {
        var order: [String] = []
        var totals: [String: (low: Int, high: Int)] = [:]
        for action in guidanceActions {
            guard case .guidanceMaterialsAction(let material) = action else { continue }
            guard PackingReview.valid(material) else { continue }
            let existing = totals[material.name] ?? (0, 0)
            let low = existing.low.addingReportingOverflow(material.quantity.lowCount)
            let high = existing.high.addingReportingOverflow(material.quantity.highCount)
            guard !low.overflow && !high.overflow else { continue }
            if totals[material.name] == nil { order.append(material.name) }
            totals[material.name] = (low.partialValue, high.partialValue)
        }

        var entries = order.map { name -> PackingMaterialChecklistEntry in
            let total = totals[name] ?? (0, 0)
            return PackingMaterialChecklistEntry(name: name, lowCount: total.low, highCount: total.high)
        }

        if let volume = boxableVolume(movingItems) {
            let estimate = HomeCapacityEstimator.boxCount(forBoxableVolume: volume)
            guard estimate.highCount > 0 else { return entries }
            entries.append(
                PackingMaterialChecklistEntry(
                    name: HomeCapacityEstimator.mediumBoxLabel, lowCount: estimate.lowCount, highCount: estimate.highCount,
                    isVolumeEstimate: true,
                ),
            )
        }
        return entries
    }
}
