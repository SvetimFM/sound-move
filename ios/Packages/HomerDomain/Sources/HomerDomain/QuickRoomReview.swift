import Foundation
import HomerContracts

/// A quick count belongs to one exact room, even when a household
/// calls both bedrooms "Bedroom". Changing a draft requires a new
/// review. The older review can only save what it actually showed.
public struct QuickRoomReview: Sendable {
    private let basis: RoomListReview.Basis
    private let stageID: UUID?
    public let room: RoomProjection
    public let lines: [QuickRoomLine]
    public let duplicates: Set<UUID>
    public let existing: Set<UUID>
    public let numbers: [UUID: [Int]]
    public let pieces: Int
    public let boxes: Int
    public let summary: String
    public var householdID: UUID { room.householdId }
    public var moveID: UUID { basis.move.id }
    public private(set) var checked = false
    public private(set) var allowDuplicates = false
    public var ready: Bool { checked && (duplicates.isEmpty || allowDuplicates) }

    public mutating func confirmCounts(_ yes: Bool) { checked = yes }
    public mutating func confirmDuplicates(_ yes: Bool) { allowDuplicates = yes }

    public static func requireDestination(_ room: RoomProjection, on board: MoveBoard) throws {
        guard board.stage != .closed, board.move.originHomeId == room.homeId,
            board.origin?.id == room.homeId, board.move.householdId == room.householdId,
            board.rooms.filter({ $0.id == room.id }) == [room]
        else { throw RoomListError(.stale) }
    }

    public init(_ draft: QuickRoom, on board: MoveBoard) throws {
        let room = draft.room
        try Self.requireDestination(room, on: board)
        guard !draft.lines.isEmpty else { throw RoomListError(.empty) }
        guard draft.lines.count <= RoomList.maxRows else { throw RoomListError(.rows) }
        var known = Set<String>()
        for item in board.items where item.roomId == room.id {
            known.formUnion(QuickPick.duplicateNames(item.label))
        }
        for box in board.boxes where box.roomId == room.id {
            known.insert(QuickPick.duplicateKey("Phone carton \(box.number)"))
            if let label = box.contentsSummary { known.formUnion(QuickPick.duplicateNames(label)) }
        }
        var rows = [QuickRoomLine]()
        var repeats = Set<UUID>()
        var found = Set<UUID>()
        var first = [String: UUID]()
        var used = Set<UUID>()
        var loose = 0
        var cartons = 0
        var entries = 0
        for (index, original) in draft.lines.enumerated() {
            guard used.insert(original.id).inserted else { throw RoomListError(.stale) }
            let line = index + 1
            let count = try RoomList.count(original.count, line: line)
            let isBox = original.isBox
            var choice = original
            guard (1...200).contains(original.label.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count)
            else { throw QuickRoomProblem.name(line) }
            let row = RoomListRow(
                line: line, room: room.name, label: original.label, quantity: isBox ? 1 : count,
                fragile: original.fragile, disposition: .move, type: isBox ? .box : .item)
            choice.label = try RoomList.validate(row, pinned: room).label
            choice.count = String(count)
            if isBox {
                cartons += count
                entries += count
            } else {
                guard let item = choice.amount, item.volume.highCuFt <= 2000, item.weight.highLb <= 5000
                else { throw QuickRoomProblem.size(line) }
                loose += count
                entries += 1
            }
            guard entries <= RoomList.maxRows else { throw RoomListError(.rows, line) }
            for key in QuickPick.duplicateNames(choice.label) {
                if known.contains(key) {
                    repeats.insert(choice.id)
                    found.insert(choice.id)
                }
                if let previous = first[key] {
                    repeats.insert(previous)
                    repeats.insert(choice.id)
                } else {
                    first[key] = choice.id
                }
            }
            rows.append(choice)
        }
        guard let allocated = BoxManifest.numbers(board.boxes, count: cartons) else { throw BoxLabelError.full }
        var labels = [UUID: [Int]]()
        var index = 0
        for row in rows where row.isBox {
            guard let n = row.quantity, index + n <= allocated.count else { throw RoomListError(.stale) }
            labels[row.id] = Array(allocated[index..<(index + n)])
            index += n
        }
        self.room = room
        lines = rows
        duplicates = repeats
        existing = found
        pieces = loose
        boxes = cartons
        numbers = labels
        basis = .init(board)
        stageID = board.phases.last?.id
        summary = draft.summary
    }

    public func isCurrent(on board: MoveBoard) -> Bool {
        basis == RoomListReview.Basis(board) && board.phases.last?.id == stageID
    }

    public func events(on board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        guard isCurrent(on: board) else { throw RoomListError(.stale) }
        guard checked else { throw RoomListError(.approval) }
        guard duplicates.isEmpty || allowDuplicates else { throw RoomListError(.duplicate) }
        let loose = lines.compactMap(\.amount)
        var events = [EventEnvelope]()
        if !loose.isEmpty {
            // These estimates stay undecided for the later moving-list
            // review. No implicit move, packed or condition command.
            events = try board.addList(
                loose, roomID: room.id, acceptDuplicates: allowDuplicates, context: context.part(0))
        }
        var index = 1
        for row in lines where row.isBox {
            guard let values = numbers[row.id], values.count == row.quantity else { throw RoomListError(.stale) }
            for n in values {
                let box = try BoxCommands.addBox(
                    householdId: householdID, homeId: room.homeId, roomId: room.id,
                    number: n, contentsSummary: row.label, fragile: row.fragile,
                    captureIds: [], itemIds: [], context: context.part(index))
                events.append(box.envelope)
                index += 1
            }
        }
        return events
    }
}

public enum QuickRoomProblem: LocalizedError, Equatable {
    case name(Int)
    case size(Int)
    public var errorDescription: String? {
        switch self {
        case .name(let i): "Line \(i). Use a name of up to 200 characters."
        case .size(let i):
            "Line \(i). This group is too large for one estimate. Reduce the count and add a separate line."
        }
    }
}
