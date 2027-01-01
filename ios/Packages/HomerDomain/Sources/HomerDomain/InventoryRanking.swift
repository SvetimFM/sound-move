import Foundation
import HomerContracts

/// Ranks items by space impact for "Make everything fit" (docs/briefs/
/// phase-2b-make-everything-fit.md): "items ranked by space impact: volume midpoint times
/// quantity, with a documented boost for likely low-priority items (garage and storage rooms,
/// duplicates, spare or guest furniture)."
///
/// Deviation from the brief's literal formula, called out in the PR: `ItemProjection.volumeRange`
/// is already "the item's estimated volume, for the whole quantity" (schemas/events/
/// ItemAdded.schema.json, `ItemCommands.confirmItem`'s own doc comment) - a box entry with
/// `quantity: 12` already has a volume covering all 12 boxes, not one box. Multiplying by
/// `quantity` again would double-count every multi-quantity entry, so the base space impact here
/// is the volume midpoint alone; it is already "quantity-adjusted" by construction.
public enum InventoryRanking {
    /// Applied when the item's room is a garage or storage room (`RoomKind`) - the brief's own
    /// first example ("garage shelving").
    static let garageOrStorageRoomBoost = 1.5
    /// Applied to every item beyond the first within the same category in this home - the
    /// brief's "duplicates".
    static let duplicateBoost = 1.25
    /// Applied when the item's label mentions "guest" or "spare" - the brief's own example
    /// ("guest mattress") and its exact wording ("spare or guest furniture").
    static let guestOrSpareBoost = 1.25
    /// Match a word, so "transparent" never becomes "spare".
    static let guestOrSpareKeywords = ["guest", "spare"]

    public struct RankedItem: Identifiable, Hashable, Sendable {
        public let item: ItemProjection
        public let isInGarageOrStorageRoom: Bool
        public let isDuplicateCategory: Bool
        public let isLikelyGuestOrSpare: Bool

        public var id: UUID { item.id }
    }

    /// Items ranked highest space impact first; ties break on item id so the order is
    /// deterministic across calls and devices, never on insertion order.
    ///
    /// - Parameters:
    ///   - items: the items to rank (callers pass moving items only - a row already set aside has
    ///     nothing left to rank for).
    ///   - roomsById: every room these items could belong to, for the garage/storage check.
    public static func rank(items: [ItemProjection], roomsById: [UUID: RoomProjection]) -> [RankedItem] {
        let duplicateCategoryIds = Self.duplicateItemIds(items: items)

        let ranked = items.map { item -> (ranked: RankedItem, spaceImpactCuFt: Double) in
            let isInGarageOrStorageRoom = [RoomKind.garage, RoomKind.storage].contains(roomsById[item.roomId]?.kind)
            let isDuplicateCategory = duplicateCategoryIds.contains(item.id)
            let isLikelyGuestOrSpare = Self.isLikelyGuestOrSpare(label: item.label)

            var boost = 1.0
            if isInGarageOrStorageRoom { boost *= garageOrStorageRoomBoost }
            if isDuplicateCategory { boost *= duplicateBoost }
            if isLikelyGuestOrSpare { boost *= guestOrSpareBoost }

            // An outdated group size must not outrank a usable current one.
            let midpoint = item.currentVolume.map { ($0.lowCuFt + $0.highCuFt) / 2 } ?? 0
            let rankedItem = RankedItem(
                item: item, isInGarageOrStorageRoom: isInGarageOrStorageRoom,
                isDuplicateCategory: isDuplicateCategory, isLikelyGuestOrSpare: isLikelyGuestOrSpare,
            )
            return (rankedItem, midpoint * boost)
        }

        return ranked
            .sorted { lhs, rhs in
                if lhs.spaceImpactCuFt != rhs.spaceImpactCuFt { return lhs.spaceImpactCuFt > rhs.spaceImpactCuFt }
                return lhs.ranked.item.id.uuidString < rhs.ranked.item.id.uuidString
            }
            .map(\.ranked)
    }

    /// Every item beyond the first (by id, for a deterministic pick) among items of the same kind:
    /// the same category and the same head noun, the last word of the label. "A second sofa, a
    /// second desk" is probably the one worth leaving behind, not the first. A sofa and a mattress
    /// share a category but aren't duplicates of each other (lead review of PR #31: grouping by
    /// category alone flagged every piece of furniture after the first). Boxes are never
    /// duplicates; many boxes is normal.
    private static func duplicateItemIds(items: [ItemProjection]) -> Set<UUID> {
        var groups: [String: [ItemProjection]] = [:]
        for item in items where item.category != .boxes {
            guard let noun = headNoun(item.label) else { continue }
            groups["\(item.category.rawValue)|\(noun)", default: []].append(item)
        }
        var duplicateIds: Set<UUID> = []
        for group in groups.values where group.count > 1 {
            for item in group.sorted(by: { $0.id.uuidString < $1.id.uuidString }).dropFirst() {
                duplicateIds.insert(item.id)
            }
        }
        return duplicateIds
    }

    /// The last word of a label, lowercased, with a plural "s" dropped: "Sectional sofa" and
    /// "Sofas" both give "sofa". `nil` for a label with no letters.
    static func headNoun(_ label: String) -> String? {
        let words = label.lowercased().split(whereSeparator: { !$0.isLetter })
        guard var last = words.last.map(String.init), !last.isEmpty else { return nil }
        if last.count > 3, last.hasSuffix("s"), !last.hasSuffix("ss") { last.removeLast() }
        return last
    }

    private static func isLikelyGuestOrSpare(label: String) -> Bool {
        let words = label.lowercased().split { $0.isLetter == false && $0.isNumber == false }
        return words.contains { guestOrSpareKeywords.contains(String($0)) }
    }
}
