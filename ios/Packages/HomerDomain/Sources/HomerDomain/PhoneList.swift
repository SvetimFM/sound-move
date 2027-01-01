import Foundation
import HomerContracts

/// A resident can take one planning list to another move. This does not
/// convey a room identity, ownership, handoff, observed size or sticker.
public struct PhoneList: Sendable {
    public struct Room: Identifiable, Sendable {
        public let id: UUID
        public let local: String
        public var display: String { local == alias ? local : "\(alias) · \(local)" }
        fileprivate let alias: String
        fileprivate let name: String?
    }

    public struct Line: Identifiable, Sendable {
        public let id: UUID
        public let local: String
        public let room: Room
        public let linkedGroups: Int
        fileprivate let name: String?
        fileprivate let source: RoomListRow

        public var isCarton: Bool { source.type == .box }
        public var containsNames: Bool { name != nil }
    }

    public struct Hold: Sendable {
        public let local: String
        public let reason: String
    }

    public struct Row: Identifiable, Sendable {
        public let id: UUID
        public let value: RoomListRow
        public let maskedName: Bool
        public let maskedRoom: Bool

        public var title: String { "\(value.quantity) × \(value.label)" }
        public var detail: String {
            [
                value.room, value.type == .box ? "One carton" : "Loose", value.disposition.rawValue.capitalized,
                value.fragile ? "Fragile" : nil,
            ].compactMap { $0 }.joined(separator: " · ")
        }
    }

    public struct Summary: Sendable {
        public let selected: [Row]
        public let loose, cartons, aside, bytes: Int
        public var problem: PhoneListError? {
            if selected.isEmpty { return .empty }
            if bytes > RoomList.limit || selected.count > RoomList.maxRows { return .size }
            return nil
        }
        public var text: String {
            "\(loose) loose · \(cartons) \(cartons == 1 ? "carton" : "cartons") · \(aside) set aside"
        }
    }

    private let basis: RoomListReview.Basis
    public let moveID: UUID
    public let householdID: UUID
    public let rooms: [Room]
    public let lines: [Line]
    public let held: [Hold]
    /// The home review can resolve counts and moving decisions, including
    /// a decision about a child that currently holds back a carton.
    public let canReviewMovingItems: Bool
    public private(set) var roomID: UUID?
    public private(set) var useRoomNames = false
    public private(set) var useLabels = false
    public private(set) var approved = false
    public private(set) var selected: Set<UUID> = []
    public var visible: [Line] { roomID.map { id in lines.filter { $0.room.id == id } } ?? lines }
    public var allIncluded: Bool { !visible.isEmpty && visible.allSatisfy { selected.contains($0.id) } }
    public var summary: Summary {
        var chosen = [Row]()
        var loose = 0
        var cartons = 0
        var aside = 0
        var bytes = PhoneListFile.headerLength
        for line in visible where selected.contains(line.id) {
            let row = rendered(line, number: chosen.count + 2)
            chosen.append(row)
            bytes += PhoneListFile.line(row.value).utf8.count
            if row.value.type == .box {
                cartons += 1
            } else if row.value.disposition == .move {
                loose += row.value.quantity
            } else {
                aside += row.value.quantity
            }
        }
        return Summary(selected: chosen, loose: loose, cartons: cartons, aside: aside, bytes: bytes)
    }

    public func rendered(_ line: Line, number: Int = 0) -> Row {
        var row = line.source
        if useLabels, let label = line.name { row.label = label }
        if useRoomNames, let name = line.room.name { row.room = name }
        return Row(
            id: line.id,
            value: .init(
                line: number, room: row.room, label: row.label, quantity: row.quantity,
                fragile: row.fragile, disposition: row.disposition, type: row.type),
            maskedName: useLabels && line.name == nil, maskedRoom: useRoomNames && line.room.name == nil)
    }

    public func matches(_ board: MoveBoard) -> Bool { basis == .init(board) }

    public mutating func chooseRoom(_ room: UUID?) {
        guard room == nil || rooms.contains(where: { $0.id == room }) else { return }
        roomID = room
        approved = false
    }

    public mutating func include(_ id: UUID, _ value: Bool) {
        guard visible.contains(where: { $0.id == id }) else { return }
        if value { selected.insert(id) } else { selected.remove(id) }
        approved = false
    }

    public mutating func selectVisible(_ value: Bool) {
        let ids = visible.map(\.id)
        if value { selected.formUnion(ids) } else { selected.subtract(ids) }
        approved = false
    }

    /// Change the current room only. Keep other room selections outside the
    /// file and leave anything set aside off, even if it was checked before.
    public mutating func selectMoving() {
        let here = visible
        selected.subtract(here.map(\.id))
        selected.formUnion(here.filter { $0.source.disposition == .move }.map(\.id))
        approved = false
    }

    public mutating func names(rooms: Bool, items: Bool) {
        useRoomNames = rooms
        useLabels = items
        approved = false
    }

    public mutating func confirm(_ on: Bool) { approved = on && summary.problem == nil }

    /// Called only by the protected writer. Round trip through the ordinary
    /// room-list reader so a quoted or edited value cannot change a count.
    public func approvedData() throws -> Data {
        let review = summary
        if let problem = review.problem { throw problem }
        guard approved else { throw PhoneListError.confirmation }
        let rows = review.selected.map(\.value)
        let bytes = try PhoneListFile.data(rows)
        guard try PhoneListFile.read(bytes) == rows else { throw PhoneListError.format }
        return bytes
    }

    public init(_ board: MoveBoard) {
        basis = .init(board)
        moveID = board.move.id
        householdID = board.move.householdId
        let source = Source(board)
        var excluded = [Hold]()
        var eligible = [Line]()
        for item in board.items where source.parents[item.id] == nil {
            if let issue = source.hold(item) {
                excluded.append(.init(local: item.label, reason: issue))
                continue
            }
            guard let room = source.places[item.roomId],
                let plan = RoomListRow.Plan(rawValue: item.disposition.rawValue)
            else { continue }
            let alias = "Piece \(eligible.count + 1)"
            let row = RoomListRow(
                line: 0, room: room.alias, label: alias, quantity: item.quantity,
                fragile: item.fragile, disposition: plan, type: .item)
            eligible.append(
                Line(
                    id: item.id, local: item.label, room: room, linkedGroups: 0,
                    name: Self.name(item.label, for: row), source: row))
        }
        for box in board.boxes {
            let local = "Box \(box.number)"
            if let issue = source.hold(box) {
                excluded.append(.init(local: local, reason: issue))
                continue
            }
            guard let room = source.places[box.roomId] else { continue }
            let members = box.itemIds.compactMap { source.items[$0] }
            let alias = "Phone carton \(box.number)"
            let row = RoomListRow(
                line: 0, room: room.alias, label: alias, quantity: 1,
                fragile: box.fragile || members.contains(where: \.fragile), disposition: .move, type: .box)
            // A generated manifest may summarize people’s private belongings.
            // Do not turn linked contents back into a free-text export.
            let summary = (box.contentsSummary ?? "").replacingOccurrences(
                of: #"^Phone carton [1-9][0-9]{0,3} · "#, with: "", options: .regularExpression)
            let label = members.isEmpty ? Self.name(summary, for: row, prefix: alias + " · ") : nil
            eligible.append(
                Line(
                    id: box.id, local: local, room: room, linkedGroups: members.count,
                    name: label, source: row))
        }
        let used = Set(eligible.map(\.room.id))
        rooms = board.rooms.compactMap { used.contains($0.id) ? source.places[$0.id] : nil }
        lines = eligible
        held = excluded
        canReviewMovingItems = board.stage != .closed && !excluded.isEmpty
            && board.moving.contains { item in
                source.places[item.roomId] != nil && !source.repeated.contains(item.id)
                    && (item.disposition == .undecided || item.quantityIsEstimate)
            }
        selected = Set(eligible.filter { $0.source.disposition == .move }.map(\.id))
    }

    private static func name(_ label: String, for row: RoomListRow, prefix: String = "") -> String? {
        guard let text = CrewText.field(label, limit: 120) else { return nil }
        // Also check the bare description. A prefix such as our old
        // carton number must not hide a second quantity in the field.
        var bare = row
        bare.label = text
        guard (try? RoomList.validate(bare)) != nil else { return nil }
        var test = row
        test.label = prefix + text
        return (try? RoomList.validate(test))?.label
    }
}

extension PhoneList {
    /// Only origin groups and cartons are candidates. Every child is owned
    /// by its carton or held with it, even if the carton cannot be copied.
    private struct Source {
        let places: [UUID: Room]
        let items: [UUID: ItemProjection]
        let parents: [UUID: Int]
        let repeated: Set<UUID>
        let conflicts: [UUID: BoxNumberConflict]
        let mentions: DescribedPieces

        init(_ board: MoveBoard) {
            let roomGroups = Dictionary(grouping: board.rooms, by: \.id)
            let names = Dictionary(grouping: board.rooms, by: { RoomList.key($0.name) })
            let short = board.rooms.indices.map { "Room " + Self.letters($0) }
            let reserved = Set(short.map(RoomList.key))
            var mapping = [UUID: Room]()
            if board.origin != nil {
                for (i, room) in board.rooms.enumerated() where roomGroups[room.id]?.count == 1 {
                    let key = RoomList.key(room.name)
                    var exported: String?
                    if names[key]?.count == 1, !reserved.contains(key),
                        let name = CrewText.field(room.name, limit: 60)
                    {
                        let test = RoomListRow(
                            line: 0, room: name, label: name, quantity: 1,
                            fragile: false, disposition: .move, type: .item)
                        exported = (try? RoomList.validate(test))?.room
                    }
                    mapping[room.id] = Room(id: room.id, local: room.name, alias: short[i], name: exported)
                }
            }
            places = mapping
            items = Dictionary(board.items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            parents = Dictionary(grouping: board.boxes.flatMap(\.itemIds), by: { $0 }).mapValues(\.count)
            let ids = board.items.map(\.id) + board.boxes.map(\.id)
            repeated = Set(Dictionary(grouping: ids, by: { $0 }).filter { $0.value.count > 1 }.keys)
            conflicts = BoxNumberConflict.index(board.boxes)
            mentions = DescribedPieces(items: board.items, boxes: board.boxes, assigned: parents)
        }

        static func letters(_ i: Int) -> String {
            var value = i
            var name = ""
            repeat {
                name = String(UnicodeScalar(UInt8(65 + value % 26))) + name
                value = value / 26 - 1
            } while value >= 0
            return name
        }

        func hold(_ item: ItemProjection) -> String? {
            if repeated.contains(item.id) { return "Check the duplicate record." }
            if places[item.roomId] == nil { return "Check the room." }
            if item.quantityIsEstimate || !(1...500).contains(item.quantity) { return "Confirm a count from 1 to 500." }
            if !ItemDisposition.allKnown.contains(item.disposition) || item.disposition == .undecided {
                return "Decide what to do with this group."
            }
            if !item.packingReasons.isEmpty { return "Review separately before packing." }
            if mentions.possible.contains(item.id) {
                return "Check the matching box description before counting this group."
            }
            return nil
        }

        func hold(_ box: BoxProjection) -> String? {
            if repeated.contains(box.id) { return "Check the duplicate record." }
            if !(1...9999).contains(box.number) || conflicts[box.id] != nil { return "Check the box number." }
            if places[box.roomId] == nil { return "Check the room." }
            if mentions.boxes[box.id] != nil { return "Match the box description to the loose group first." }
            if !PackingReason.check(box.contentsSummary ?? "").isEmpty { return "Review separately before packing." }
            for child in box.itemIds {
                guard parents[child] == 1, let item = items[child] else { return "Match each item to one carton." }
                if let issue = hold(item) { return "Inside this carton · " + issue }
                if item.disposition != .move { return "Check the item set aside inside this carton." }
            }
            return nil
        }
    }
}
