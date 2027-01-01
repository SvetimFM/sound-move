import Foundation
import HomerContracts

/// What a resident has actually recorded, even with open reviews,
/// estimated quantities, or a whole room that is going to be left behind.
/// Box numbers and proposed objects are never extra pieces in this count.
public struct InventoryProgress: Sendable {
    public struct Room: Sendable, Identifiable {
        public let place: RoomProjection
        public let title: String
        public let items: [ItemProjection]
        public let counts: String?
        public var id: UUID { place.id }
        public var disclosure: String { items.count == 1 ? "1 inventory line" : "\(items.count) inventory lines" }
    }

    public let title: String
    public let detail: String
    public let counts: String?
    public let coverage: String?
    public let rooms: [Room]
    public let startsWithList: Bool

    private static func label(_ items: [ItemProjection], action: String) -> String {
        let estimated = items.contains(where: \.quantityIsEstimate)
        let count = items.reduce(0) { $0 + $1.quantity }
        return "\(estimated ? "About " : "")\(count) \(count == 1 ? "piece" : "pieces") \(action)"
    }

    private static func counts(_ items: [ItemProjection]) -> String? {
        guard !items.isEmpty else { return nil }
        let included = InventoryTotals.movingItems(items)
        let aside = InventoryTotals.setAsideItems(items)
        var parts = [String]()
        if !included.isEmpty { parts.append(label(included, action: "included")) }
        if !aside.isEmpty { parts.append(label(aside, action: "set aside")) }
        return parts.joined(separator: " · ")
    }

    public init(_ board: MoveBoard) {
        startsWithList = board.move.captureIntent == .haveInventory && board.items.isEmpty && board.boxes.isEmpty
        let byRoom = Dictionary(grouping: board.items, by: \.roomId)
        let names = Dictionary(grouping: board.rooms) { PieceSearch.fold($0.name) }
        var seen = [String: Int]()
        var listed = 0
        rooms = board.rooms.map { room in
            let key = PieceSearch.fold(room.name)
            seen[key, default: 0] += 1
            let count = names[key]?.count ?? 1
            var name = room.name
            if count > 1 {
                let kind = RoomKind.allKnown.contains(room.kind) ? room.kind.rawValue.capitalized : "Room"
                name += " · \(seen[key, default: 1]) of \(count) (\(kind))"
            }
            let items = byRoom[room.id] ?? []
            if !items.isEmpty { listed += 1 }
            return Room(place: room, title: name, items: items, counts: Self.counts(items))
        }
        counts = Self.counts(board.items)
        let unplaced = byRoom.keys.count > listed
        if unplaced {
            coverage = "Some items have no matching room. Check the moving list before relying on the totals."
        } else if listed > 0 && rooms.count > 1 {
            coverage = "Entries in \(listed) of \(rooms.count) rooms"
        } else {
            coverage = nil
        }
        if let size = board.transportSize {
            title = size
            detail =
                "Estimate for moving and undecided items. Check quantities and bulky pieces. Box labels add no size or weight."
        } else if board.moving.contains(where: \.needsSizing) {
            title = "Check sizes for a total"
            detail =
                "Open the flagged entries to update the size for each quantity. Undecided items count toward the move."
        } else if !board.items.isEmpty && board.moving.isEmpty {
            title = "All listed items are set aside"
            detail = "Their records stay here. Box labels add no size or weight."
        } else if board.stage == .closed {
            title = "Room records"
            detail = "Open a room to look back at its photos and measurements."
        } else if startsWithList {
            title = "Start with your list"
            detail = "Scan a printed page, paste a note or open a file. Add each room as you go."
        } else {
            title = "One room at a time"
            detail = "Add a room for Quick picks, photos and room scans on supported devices. Or start with a list."
        }
    }

    public static func line(_ item: ItemProjection) -> String {
        "\(item.quantityIsEstimate ? "About " : "")\(item.quantity) × \(item.label)"
    }
}
