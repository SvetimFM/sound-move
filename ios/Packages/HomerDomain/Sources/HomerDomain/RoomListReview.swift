import Foundation
import HomerContracts

/// The clipboard or file is not part of this review. Only the visible edits
/// can become commands. Never infer identities from similar names.
public struct RoomListReview: Sendable {
    public let moveID: UUID
    public let householdID: UUID
    private let basis: Basis
    public private(set) var rows: [RoomListRow]
    public private(set) var skipped: Set<Int> = []
    public private(set) var summary: Summary
    public private(set) var checked = false
    public private(set) var keepDuplicates = false

    struct Basis: Sendable, Equatable {
        let move: MoveProjection
        let origin: HomeProjection?
        let rooms: [RoomProjection]
        let items: [ItemProjection]
        let boxes: [BoxProjection]
        let stage: MoveStageChangedStage

        init(_ board: MoveBoard) {
            move = board.move
            origin = board.origin
            rooms = board.rooms
            items = board.items
            boxes = board.boxes
            stage = board.stage
        }
    }

    public struct Summary: Sendable, Equatable {
        public fileprivate(set) var selected = [RoomListRow]()
        public fileprivate(set) var rooms = 0
        public fileprivate(set) var newRooms = 0
        public fileprivate(set) var pieces = 0
        public fileprivate(set) var boxes = 0
        public fileprivate(set) var excluded = 0
        public fileprivate(set) var duplicates = Set<Int>()
        public fileprivate(set) var alreadyListed = Set<Int>()
        public fileprivate(set) var needsSizing = Set<Int>()
        public fileprivate(set) var boxNumbers = [Int: Int]()
        public fileprivate(set) var roomNames = [Int: String]()

        public var title: String {
            let name = rooms == 1 ? "room" : "rooms"
            return "\(rooms) \(name) · \(pieces) loose · \(boxes) \(boxes == 1 ? "box" : "boxes")"
        }
    }

    public init(_ values: [RoomListRow], on board: MoveBoard) throws {
        try self.init(values, on: board, excluding: [])
    }

    private init(_ values: [RoomListRow], on board: MoveBoard, excluding: Set<Int>) throws {
        guard !values.isEmpty else { throw RoomListError(.empty) }
        guard values.count <= RoomList.maxRows else { throw RoomListError(.rows) }
        guard Set(values.map(\.line)).count == values.count,
            values.allSatisfy({ (1...RoomList.limit).contains($0.line) })
        else { throw RoomListError(.stale) }
        guard board.origin != nil, board.stage != .closed else { throw RoomListError(.stale) }
        moveID = board.move.id
        householdID = board.move.householdId
        basis = Basis(board)
        rows = try values.map(RoomList.validate)
        skipped = excluding
        summary = try Self.review(rows, skipped: excluding, basis: basis)
    }

    public var ready: Bool {
        checked && !summary.selected.isEmpty && (summary.duplicates.isEmpty || keepDuplicates)
    }

    public func isCurrent(on board: MoveBoard) -> Bool { basis == Basis(board) }

    /// If sync changed the other inventory, explicitly review those changes.
    /// Retain local edits and exclusions. Never carry forward the confirmation.
    public func refreshed(on board: MoveBoard) throws -> Self {
        guard board.move.id == moveID, board.move.householdId == householdID else { throw RoomListError(.stale) }
        return try Self(rows, on: board, excluding: skipped)
    }

    public mutating func confirmCounts(_ on: Bool) { checked = on }
    public mutating func confirmDuplicates(_ on: Bool) { keepDuplicates = on }

    /// Keep skipped lines visible so an accidental skip is reversible.
    /// Validate an edit before disturbing any other unsaved correction.
    public mutating func replace(_ value: RoomListRow) throws {
        guard let index = rows.firstIndex(where: { $0.line == value.line }) else { throw RoomListError(.stale) }
        var replacement = rows
        replacement[index] = try RoomList.validate(value)
        try revise(replacement, skipped: skipped)
    }
    public mutating func include(_ line: Int, _ on: Bool) throws {
        guard rows.contains(where: { $0.line == line }) else { throw RoomListError(.stale) }
        try revise(rows, skipped: on ? skipped.subtracting([line]) : skipped.union([line]))
    }
    private mutating func revise(_ replacement: [RoomListRow], skipped next: Set<Int>) throws {
        summary = try Self.review(replacement, skipped: next, basis: basis)
        skipped = next
        rows = replacement
        checked = false
        keepDuplicates = false
    }

    private struct Identity: Hashable {
        let room: String
        let name: String
    }

    private static func review(_ rows: [RoomListRow], skipped: Set<Int>, basis: Basis) throws -> Summary {
        let rooms = Dictionary(grouping: basis.rooms) { RoomList.key($0.name) }
        let present = Dictionary(basis.rooms.map { ($0.id, RoomList.key($0.name)) }, uniquingKeysWith: { a, _ in a })
        var known = Set<Identity>()
        for item in basis.items {
            if let room = present[item.roomId] {
                known.formUnion(QuickPick.duplicateNames(item.label).map { Identity(room: room, name: $0) })
            }
        }
        for box in basis.boxes {
            if let room = present[box.roomId] {
                known.insert(.init(room: room, name: QuickPick.duplicateKey("Phone carton \(box.number)")))
                if let name = box.contentsSummary {
                    known.formUnion(QuickPick.duplicateNames(name).map { Identity(room: room, name: $0) })
                }
            }
        }
        var first = [Identity: Int]()
        var names = [String: String]()
        var bag = Summary()
        let used = Set(basis.boxes.map(\.number))
        var number = 1
        for var row in rows where !skipped.contains(row.line) {
            let k = RoomList.key(row.room)
            if let matches = rooms[k] {
                guard matches.count == 1 else { throw RoomListError(.ambiguous, row.line) }
                names[k] = matches[0].name
            } else if names[k] == nil {
                names[k] = row.room
                bag.newRooms += 1
            }
            row.room = names[k] ?? row.room
            bag.roomNames[row.line] = row.room
            for name in QuickPick.duplicateNames(row.label) {
                let id = Identity(room: k, name: name)
                if known.contains(id) {
                    bag.duplicates.insert(row.line)
                    bag.alreadyListed.insert(row.line)
                }
                if let prior = first[id] {
                    bag.duplicates.insert(prior)
                    bag.duplicates.insert(row.line)
                } else {
                    first[id] = row.line
                }
            }

            if row.type == .box {
                while used.contains(number) { number += 1 }
                guard number <= 9999 else { throw RoomListError(.full, row.line) }
                bag.boxNumbers[row.line] = number
                number += 1
                bag.boxes += 1
            } else {
                if row.disposition == .move { bag.pieces += row.quantity } else { bag.excluded += row.quantity }
                if row.unsized { bag.needsSizing.insert(row.line) }
            }
            bag.selected.append(row)
        }
        bag.rooms = names.count
        return bag
    }

    /// Call again inside the SQLite writer. A new duplicate, a phase change
    /// or a newly assigned carton number must never slip through.
    public func events(on board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        guard isCurrent(on: board) else { throw RoomListError(.stale) }
        guard checked, !summary.selected.isEmpty else { throw RoomListError(.approval) }
        guard keepDuplicates || summary.duplicates.isEmpty else { throw RoomListError(.duplicate) }
        guard try Self.review(rows, skipped: skipped, basis: basis) == summary else { throw RoomListError(.stale) }
        let (actor, human) = EventEnvelopeBuilder.userActionProvenance(context: context)
        var events = [EventEnvelope]()
        var slot = 0
        func allocate() -> UUID {
            defer { slot += 1 }
            return DeterministicID.derive(from: context.commandId, index: slot)
        }
        func write(_ event: HomerEvent, _ type: StreamType, _ id: UUID, line: Int, sizing: Bool = false) throws {
            var origin = human
            let at = SourceLocator(
                page: nil, section: "Reviewed list · line \(line)", quote: nil,
                charStart: nil, charEnd: nil, frameMs: nil, boundingBox: nil)
            let source = SourceRef(kind: .userInput, id: context.commandId.uuidString, locator: at)
            origin.append(
                .init(
                    source: source,
                    extractor: .init(
                        kind: .rule, task: "room_list", taskVersion: "1", model: nil, promptVersion: nil, runId: nil),
                    confidence: nil))
            if sizing {
                origin.append(
                    .init(
                        source: .init(kind: .derived, id: context.commandId.uuidString, locator: nil),
                        extractor: .init(
                            kind: .rule, task: "packed_size_v1", taskVersion: "1", model: nil, promptVersion: nil,
                            runId: nil), confidence: 0.3))
            }
            events.append(
                try EventEnvelopeBuilder.makeEnvelope(
                    index: slot, householdId: householdID, streamType: type,
                    streamId: id, event: event, actor: actor, provenance: origin, proposalId: nil, context: context))
            slot += 1
        }
        let home = board.move.originHomeId
        var known = Dictionary(board.rooms.map { (RoomList.key($0.name), $0.id) }, uniquingKeysWith: { a, _ in a })
        for row in summary.selected {
            let key = RoomList.key(row.room)
            let room: UUID
            if let matched = known[key] {
                room = matched
            } else {
                room = allocate()
                known[key] = room
                try write(
                    .roomAdded(.init(type: "room.added", homeId: home, roomId: room, name: row.room, kind: .other)),
                    .household, householdID, line: row.line)
            }
            let id = allocate()
            if row.type == .box {
                guard let number = summary.boxNumbers[row.line] else { throw RoomListError(.stale) }
                try write(
                    .boxAdded(
                        .init(
                            type: "box.added", boxId: id, number: number, homeId: home, roomId: room,
                            contentsSummary: row.label, fragile: row.fragile, captureIds: [], itemIds: [])), .box, id,
                    line: row.line)
            } else {
                let details = row.inventory
                let category: ItemCategory = details.size == .carton ? .other : details.size.bands.4
                let added = ItemAdded(
                    type: "item.added", itemId: id, label: row.label, category: category,
                    quantity: row.quantity, quantityIsEstimate: false, volume: details.importedVolume,
                    weight: details.importedWeight,
                    dimensionRange: nil, fragile: row.fragile, disassemblyNotes: nil, homeId: home, roomId: room)
                try write(.itemAdded(added), .item, id, line: row.line, sizing: true)
                let choice = ItemDisposition(rawValue: row.disposition.rawValue)
                try write(
                    .itemDispositionSet(.init(type: "item.disposition_set", itemId: id, disposition: choice)),
                    .item, id, line: row.line)
            }
        }
        return events
    }
}
extension RoomListRow {
    var inventory: InventoryLine { .init(label, quantity: quantity, fragile: fragile) }
    public var unsized: Bool {
        let item = inventory
        return item.importedVolume.highCuFt <= 0 || item.importedWeight.highLb <= 0
    }

    public var sizeSummary: String? {
        guard type == .item else { return nil }
        let line = inventory
        guard !unsized else { return "Review the size after adding this group." }
        let v = InventoryPrecision.recorded(line.importedVolume, count: quantity)
        let w = InventoryPrecision.recorded(line.importedWeight, count: quantity)
        return
            "\(InventoryPrecision.range(v.lowCuFt, v.highCuFt)) ft³ · \(InventoryPrecision.range(w.lowLb, w.highLb)) lb"
    }
}
