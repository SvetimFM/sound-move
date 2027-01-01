import Foundation
import HomerContracts

/// Compare structured item facts. A separate request scope binds the
/// actual move, room, item identity, date and responsibility. Never join
/// editable fields using a delimiter or drop count uncertainty.
public struct PackingGuidanceFingerprint: Hashable, Sendable {
    private let label: String
    private let category: ItemCategory
    private let quantity, rangeQuantity: Int
    private let fragile, highValue, approximate: Bool
    private let notes: String?
    private let length: DimensionRange?
    private let volume: VolumeRange
    private let weight: WeightRange

    public init(item: ItemProjection) {
        label = item.label
        category = item.category
        quantity = item.quantity
        rangeQuantity = item.rangeQuantity
        fragile = item.fragile
        highValue = item.highValue
        approximate = item.quantityIsEstimate
        notes = item.disassemblyNotes
        length = item.dimensionRange
        volume = item.volumeRange
        weight = item.weightRange
    }
}

public struct PackingGuidanceCacheEntry: Sendable {
    public let fingerprint: PackingGuidanceFingerprint
    public let actions: [GuidanceCard]
    public let generatedAt: Date

    public init(fingerprint: PackingGuidanceFingerprint, actions: [GuidanceCard], generatedAt: Date) {
        self.fingerprint = fingerprint
        self.actions = actions
        self.generatedAt = generatedAt
    }
}

/// What to do about a cached entry for an item - the two outcomes `PackingGuidanceCachePolicy`
/// can return.
public enum PackingGuidanceCacheDecision: Equatable, Sendable {
    /// The cached cards are still valid for this item - show them, no call needed.
    case reuse([GuidanceCard])
    /// Nothing cached, or the item has changed since it was cached - call packing_guidance again.
    case regenerate
}

/// The pure decision of whether a cached packing_guidance result can still be shown for an item,
/// or must be regenerated (docs/briefs/core-2-3-packing.md Core 3: "cache invalidation when an
/// item changes" - the exit criterion this type exists to satisfy). Storage itself (where a cache
/// entry actually lives between app launches) is the caller's concern - `AppEnvironment` or
/// HomerData hold entries and ask this policy what to do with them; this type never touches disk
/// or the network.
public enum PackingGuidanceCachePolicy {
    /// `cached` is `nil` when nothing has ever been generated for this item yet.
    public static func decision(for item: ItemProjection, cached: PackingGuidanceCacheEntry?)
        -> PackingGuidanceCacheDecision
    {
        guard let cached, cached.fingerprint == PackingGuidanceFingerprint(item: item) else {
            return .regenerate
        }
        return .reuse(cached.actions)
    }
}
