import Foundation
import HomerContracts

/// The slice of a household item `QuoteInventoryMatcher.matchInventory` needs, independent of
/// however the item-creation feature (docs/briefs/phase-1d-diff-and-risk.md's "another builder
/// runs the inventory review UI in parallel") ends up projecting items. That later phase adapts
/// its item projections to this shape; this package never reads a full item projection itself.
public struct InventoryItemSummary: Hashable, Sendable {
    /// The item as the household named it (docs/glossary.md: Item). Matched against a quote's
    /// `QuoteInventoryItem.description` by normalized label tokens and the category synonym
    /// table (`QuoteInventoryMatcher`).
    public let label: String
    public let category: ItemCategory
    /// How many of this item the household has (a counted group like "~35 books" has the group's
    /// count here, docs/glossary.md: Item).
    public let quantity: Int
    /// Null until a volume estimate exists for this item.
    public let volumeRange: VolumeRange?
    /// Weight for the whole line. Never a single-article loss calculation.
    public let weightRange: WeightRange?

    public init(label: String, category: ItemCategory, quantity: Int, volumeRange: VolumeRange?, weightRange: WeightRange?) {
        self.label = label
        self.category = category
        self.quantity = quantity
        self.volumeRange = volumeRange
        self.weightRange = weightRange
    }
}
