import Foundation
import HomerContracts

/// The crew briefing's load-order heuristic (docs/briefs/phase-2d-diy-and-container-moves.md part
/// 2d-2 "Crew briefing card": "a documented load-order heuristic (heavy and large first, then
/// boxes by destination room)"). Deterministic and pure, like every other ordering in this
/// package - no randomness, no "ask a model" path (CLAUDE.md invariant 4).
///
/// Order loose groups by upper weight, then upper volume, then a stable
/// tie break. This suggests an order to discuss. It never certifies a safe
/// lift, stack or load. The household utility below groups boxes by private
/// room name. CrewList applies the loose ordering to eligible groups only
/// and groups cartons using the visible room marker.
public enum LoadOrderHeuristic {
    public enum Entry: Hashable, Sendable {
        case item(ItemProjection)
        case box(BoxProjection)

        /// Household display only. CrewHandout applies separate privacy checks.
        public var displayLabel: String {
            switch self {
            case .item(let item):
                return item.label
            case .box(let box):
                return "Box \(box.number)"
            }
        }
    }

    /// `roomsById` supplies each box's room name; a box whose room isn't in the map (shouldn't
    /// happen under `EventOrder`) sorts under an empty room name.
    public static func order(items: [ItemProjection], boxes: [BoxProjection], roomsById: [UUID: RoomProjection])
        -> [Entry]
    {
        let sortedItems = byWeight(InventoryTotals.movingItems(items))
        let sortedBoxes = boxes.sorted { lhs, rhs in
            let lhsRoom = roomsById[lhs.roomId]?.name ?? ""
            let rhsRoom = roomsById[rhs.roomId]?.name ?? ""
            if lhsRoom != rhsRoom { return lhsRoom < rhsRoom }
            if lhs.number != rhs.number { return lhs.number < rhs.number }
            return lhs.id.uuidString < rhs.id.uuidString
        }

        return sortedItems.map(Entry.item) + sortedBoxes.map(Entry.box)
    }

    /// Ignore estimates invalidated by changed quantities. The weight and volume
    /// here are for the entire line. Missing figures do not prove a light load.
    static func byWeight(_ items: [ItemProjection]) -> [ItemProjection] {
        items.sorted { lhs, rhs in
            let a = lhs.currentWeight?.highLb ?? 0
            let b = rhs.currentWeight?.highLb ?? 0
            if a != b { return a > b }
            let x = lhs.currentVolume?.highCuFt ?? 0
            let y = rhs.currentVolume?.highCuFt ?? 0
            if x != y { return x > y }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
