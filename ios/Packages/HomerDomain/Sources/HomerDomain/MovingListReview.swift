import Foundation
import HomerContracts

public enum MovingListError: Error, LocalizedError, Equatable {
    case empty, changed, undo

    public var errorDescription: String? {
        switch self {
        case .empty: "Select the belongings you want to move first."
        case .changed: "The inventory changed. Nothing was confirmed. Refresh the list and check the latest choices."
        case .undo:
            "The list changed after confirmation. No items were changed. Check individual choices in \(MoveDestination.rooms.label)."
        }
    }
}

/// Only records that still need a decision appear here. A button that acts on
/// a room cannot act on another room with the same name or on another box.
public struct MovingListReview: Equatable, Sendable {
    public struct Count: Equatable, Sendable {
        public let lines: Int
        public let pieces: Int
        public var text: String {
            "\(pieces) \(pieces == 1 ? "piece" : "pieces") on \(lines) \(lines == 1 ? "line" : "lines")"
        }
        init(_ items: [ItemProjection]) {
            lines = items.count
            pieces = items.reduce(0) { $0 + $1.quantity }
        }
    }
    public struct Row: Identifiable, Equatable, Sendable {
        public let item: ItemProjection
        public let room: String
        public let flag: String?
        public var canCorrect: Bool { flag != nil && !missingRoom }
        fileprivate var missingRoom = false
        public var id: UUID { item.id }
        public var summary: String {
            let count = item.quantityIsEstimate ? "About \(item.quantity)" : String(item.quantity)
            return "\(count) × \(item.label)"
        }
        public var note: String? {
            let details = [item.fragile ? "Fragile" : nil, item.highValue ? "Valuable" : nil].compactMap { $0 }
            return details.isEmpty ? nil : details.joined(separator: " · ")
        }
        public var editLabel: String {
            "\(summary) · \(room)"
        }
    }
    public struct Room: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let title: String
        public let rows: [Row]
        public let count: Count
        fileprivate let ids: Set<UUID>
    }

    public let moveID: UUID
    public let householdID: UUID
    public let origin: UUID
    public let rooms: [Room]
    public let ready: Count
    public let checkFirst: [Row]
    public let alreadyMoving: Int
    public let setAside: Int
    public private(set) var selected = Set<UUID>()
    public var hasWork: Bool { ready.lines > 0 || !checkFirst.isEmpty }
    public var invitation: String {
        if ready.lines == 0 { return "Check quantities and sizes · \(checkFirst.count)" }
        return "Confirm what’s moving · \(ready.pieces) \(ready.pieces == 1 ? "piece" : "pieces")"
    }
    public var selectedCount: Count { Count(chosen) }
    public var selectedRange: InventoryBand? { InventoryBand(chosen) }
    public var allSelected: Bool { !eligible.isEmpty && selected == eligible }
    public var remaining: Int { ready.lines - selected.count }
    private let eligible: Set<UUID>
    private let snapshot: [ItemProjection]
    private let roomSnapshot: [RoomProjection]
    private var chosen: [ItemProjection] { snapshot.filter { selected.contains($0.id) } }

    public init(_ board: MoveBoard) {
        moveID = board.move.id
        householdID = board.move.householdId
        origin = board.move.originHomeId
        snapshot = board.items
        roomSnapshot = board.rooms
        alreadyMoving = board.items.filter { $0.disposition == .move }.count
        setAside = board.items.count - board.moving.count

        let byRoom = Dictionary(grouping: board.moving, by: \.roomId)
        let names = Dictionary(grouping: board.rooms, by: { $0.name.lowercased() })
        var groups = [Room]()
        var pending = [Row]()
        var all = [ItemProjection]()
        for room in board.rooms {
            guard let items = byRoom[room.id] else { continue }
            let key = room.name.lowercased()
            let title: String
            if let siblings = names[key], siblings.count > 1, let pos = siblings.firstIndex(of: room) {
                title = "\(room.name) · \(pos + 1) of \(siblings.count)"
            } else {
                title = room.name
            }
            var rows = [Row]()
            for item in items {
                let issue: String?
                if item.quantityIsEstimate {
                    issue = "Confirm the actual count"
                } else if item.needsSizing {
                    issue = "Check size for this count"
                } else {
                    issue = nil
                }
                let line = Row(item: item, room: title, flag: issue)
                if issue != nil { pending.append(line) } else if item.disposition == .undecided { rows.append(line) }
            }
            guard !rows.isEmpty else { continue }
            let records = rows.map(\.item)
            groups.append(.init(id: room.id, title: title, rows: rows, count: Count(records), ids: Set(rows.map(\.id))))
            all += records
        }
        let known = Set(board.rooms.map(\.id))
        for item in board.moving where !known.contains(item.roomId) {
            pending.append(
                .init(item: item, room: "Room unavailable", flag: "Check the room after syncing", missingRoom: true))
        }
        rooms = groups
        checkFirst = pending
        ready = Count(all)
        eligible = Set(all.map(\.id))
    }

    public func inRoom(_ room: Room) -> Int { room.ids.intersection(selected).count }
    public func includesAll(_ room: Room) -> Bool { room.ids.isSubset(of: selected) }
    public mutating func includeAll(_ on: Bool) { selected = on ? eligible : [] }
    public mutating func include(_ on: Bool, room id: UUID) {
        guard let group = rooms.first(where: { $0.id == id }) else { return }
        if on { selected.formUnion(group.ids) } else { selected.subtract(group.ids) }
    }
    public mutating func include(_ on: Bool, item id: UUID) {
        guard eligible.contains(id) else { return }
        if on { selected.insert(id) } else { selected.remove(id) }
    }

    /// A correction can preserve unrelated explicit selections. A changed or
    /// newly arrived row can never inherit a check, even under the same ID.
    public func refreshing(_ board: MoveBoard) -> Self {
        var result = Self(board)
        guard board.move.id == moveID, board.move.householdId == householdID,
            board.move.originHomeId == origin
        else { return result }
        let unchanged = Set(chosen)
        for item in board.items where unchanged.contains(item) {
            result.include(true, item: item.id)
        }
        return result
    }

    public func matches(_ board: MoveBoard) -> Bool {
        board.move.householdId == householdID && board.move.id == moveID && board.move.originHomeId == origin
            && board.items == snapshot && board.rooms == roomSnapshot
    }

    /// One normal item.disposition_set per reviewed item. No new subject
    /// owns a duplicate list of names that could outlive an item deletion.
    public func commands(on board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        guard !selected.isEmpty else { throw MovingListError.empty }
        guard matches(board), chosen.count == selected.count, selected.isSubset(of: eligible)
        else { throw MovingListError.changed }
        return try changes(.move, context: context)
    }

    /// This method constructs a command. The store also verifies that each
    /// most recent disposition is still the event in the original receipt.
    public func reverse(on board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        guard board.move.householdId == householdID, board.move.id == moveID, board.move.originHomeId == origin,
            !selected.isEmpty, board.rooms == roomSnapshot, board.items.count == snapshot.count
        else { throw MovingListError.undo }
        for (current, old) in zip(board.items, snapshot) {
            guard selected.contains(old.id) ? current == old.afterMovingDecision : current == old
            else { throw MovingListError.undo }
        }
        return try changes(.undecided, context: context)
    }

    private func changes(_ value: ItemDisposition, context: CommandContext) throws -> [EventEnvelope] {
        try chosen.enumerated().map { index, item in
            try ItemCommands.setDisposition(
                householdId: householdID, itemId: item.id, disposition: value, context: context.part(index))
        }
    }
}

extension ItemProjection {
    fileprivate var afterMovingDecision: Self { withDisposition(.move) }

    func withDisposition(_ decision: ItemDisposition) -> Self {
        .init(
            id: id, householdId: householdId, homeId: homeId, roomId: roomId, label: label, category: category,
            quantity: quantity, quantityIsEstimate: quantityIsEstimate, volumeRange: volumeRange,
            weightRange: weightRange,
            dimensionRange: dimensionRange, fragile: fragile, disassemblyNotes: disassemblyNotes, disposition: decision,
            rangeQuantity: rangeQuantity, highValue: highValue)
    }
}
