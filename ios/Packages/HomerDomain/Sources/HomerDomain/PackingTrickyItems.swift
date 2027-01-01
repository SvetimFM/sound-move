import Foundation
import HomerContracts

/// Which of a room's confirmed items are "tricky" to pack (docs/briefs/core-2-3-packing.md Core 3:
/// "room screens for the room's tricky items (fragile, large, or with disassembly notes)") - the
/// ones worth surfacing a "How to pack this" card for without the user having to ask.
public enum PackingTrickyItems {
    /// An item's `volumeRange.highCuFt` at or above this counts as "large" - roughly a bulky
    /// single piece of furniture (a dresser, a wardrobe), not a size one person would casually
    /// carry. A documented heuristic cutoff, not a measurement - `inventory-priors.json`'s own
    /// furniture category starts its range in this neighborhood.
    public static let largeVolumeThresholdCuFt = 15.0

    public static func isTricky(_ item: ItemProjection) -> Bool {
        item.fragile || item.volumeRange.highCuFt >= largeVolumeThresholdCuFt || !(item.disassemblyNotes ?? "").isEmpty
    }

    /// `items`, filtered to the tricky ones, in their given order.
    public static func tricky(in items: [ItemProjection]) -> [ItemProjection] {
        items.filter(isTricky)
    }
}
