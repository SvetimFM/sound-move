import Foundation
import HomerContracts

public enum PhotoTallyError: LocalizedError, Equatable {
    case changed, noSelection, empty, limit, outside, overlap(Int), invalid, missing

    public var errorDescription: String? {
        switch self {
        case .changed: "The room or list changed. Return to Quick picks and check this room again."
        case .noSelection: "Choose what you’re counting first."
        case .empty: "Count at least one piece."
        case .limit: "That’s 96 pieces in one picture. Check these counts before starting another."
        case .outside: "Tap inside the picture or use Add one."
        case .overlap(let i): "Near mark \(i). Check that piece first. Use Add one for a different piece nearby."
        case .invalid: "That count would exceed this list’s limits. Check counts and sizes in Quick picks."
        case .missing: "That mark is no longer here."
        }
    }
}

/// A human count, never an assertion of detection, pickup or receipt.
/// No photo bytes, source identifier, metadata, or persistence layer.
public struct PhotoTally: Sendable {
    public struct Spot: Sendable, Equatable {
        public let x, y: Double

        fileprivate init(_ x: Double, _ y: Double, width: Double, height: Double) throws {
            guard [x, y, width, height].allSatisfy(\.isFinite), width > 0, height > 0,
                (0...width).contains(x), (0...height).contains(y)
            else { throw PhotoTallyError.outside }
            self.x = x / width
            self.y = y / height
        }
    }

    public struct Mark: Sendable, Equatable, Identifiable {
        public let id: Int
        public let pick: QuickPick
        public let spot: Spot?
        public let name: String
    }

    public struct Change: Sendable, Equatable, Identifiable {
        public let pick: QuickPick
        public let name: String
        public let starting, added, result: Int
        public var id: String { pick.id }
        public var summary: String { "\(name) · \(starting) + \(added) = \(result)" }
        public var spoken: String { "\(name), \(starting) already in the draft, plus \(added), now \(result)" }
    }

    public static let limit = 96
    public let photo = UUID()
    public let choices: [QuickPick]
    public private(set) var selected: QuickPick?
    public private(set) var marks: [Mark] = []
    public private(set) var revision = UUID()
    public let original: QuickRoom
    public let moveID: UUID
    public var room: RoomProjection { original.room }
    private let language: QuickPick.Language
    private var draft: QuickRoom
    private var serial = 0

    public init(_ original: QuickRoom, on board: MoveBoard, kind: RoomKind, language: QuickPick.Language) throws {
        do {
            try QuickRoomReview.requireDestination(original.room, on: board)
            if !original.lines.isEmpty { _ = try QuickRoomReview(original, on: board) }
        } catch let issue as RoomListError where issue.problem == .stale { throw PhotoTallyError.changed }
        catch { throw PhotoTallyError.invalid }
        self.original = original
        draft = original
        self.language = language
        choices = QuickPick.suggestions(for: kind)
        moveID = board.move.id
    }

    public var status: String {
        "\(marks.count) \(marks.count == 1 ? "piece" : "pieces") counted"
    }

    public var summary: String { draft.summary }

    public func label(_ pick: QuickPick) -> String {
        original.line(for: pick)?.label ?? pick.name(language)
    }

    public var changes: [Change] {
        choices.compactMap { pick in
            let n = marks.filter { $0.pick == pick }.count
            guard n > 0, let total = draft.line(for: pick)?.quantity else { return nil }
            return Change(pick: pick, name: label(pick), starting: original.line(for: pick)?.quantity ?? 0,
                          added: n, result: total)
        }
    }

    public func accepts(_ board: MoveBoard, owner: UUID?, current: QuickRoom) -> Bool {
        guard owner == room.householdId, board.move.id == moveID, original == current else { return false }
        do {
            try QuickRoomReview.requireDestination(room, on: board)
            return true
        } catch { return false }
    }

    public mutating func choose(_ pick: QuickPick) throws {
        guard choices.contains(pick) else { throw PhotoTallyError.noSelection }
        selected = pick
    }

    /// A tap is relative to the fitted, upright image only. Keep the
    /// position in image space. The collision radius stays in points.
    public mutating func tap(x: Double, y: Double, width: Double, height: Double, on board: MoveBoard) throws {
        guard selected != nil else { throw PhotoTallyError.noSelection }
        let spot = try Spot(x, y, width: width, height: height)
        for mark in marks {
            guard let previous = mark.spot else { continue }
            let dx = (previous.x - spot.x) * width
            let dy = (previous.y - spot.y) * height
            if hypot(dx, dy) < 28 { throw PhotoTallyError.overlap(mark.id) }
        }
        try add(spot, on: board)
    }

    public mutating func addOne(on board: MoveBoard) throws { try add(nil, on: board) }

    private mutating func add(_ spot: Spot?, on board: MoveBoard) throws {
        guard let pick = selected else { throw PhotoTallyError.noSelection }
        guard marks.count < Self.limit else { throw PhotoTallyError.limit }
        guard board.move.id == moveID else { throw PhotoTallyError.changed }
        var next = draft
        do {
            try next.step(pick, language: language, by: 1)
            _ = try QuickRoomReview(next, on: board)
        } catch let issue as RoomListError where issue.problem == .stale { throw PhotoTallyError.changed }
        catch { throw PhotoTallyError.invalid }
        draft = next
        serial += 1
        marks.append(Mark(id: serial, pick: pick, spot: spot, name: label(pick)))
        revision = UUID()
    }

    public mutating func remove(_ id: Int) throws {
        guard let index = marks.firstIndex(where: { $0.id == id }) else { throw PhotoTallyError.missing }
        let pick = marks[index].pick
        let before = original.line(for: pick)?.quantity ?? 0
        guard let value = draft.line(for: pick)?.quantity, value > before else { throw PhotoTallyError.changed }
        try draft.step(pick, language: language, by: -1)
        marks.remove(at: index)
        // Restore the exact original text if the resident removed all
        // additions to this kind, including accepted formatting.
        if value == before + 1, let previous = original.line(for: pick) {
            try draft.change(previous)
        }
        revision = UUID()
    }

    public mutating func undo() throws {
        guard let last = marks.last else { throw PhotoTallyError.empty }
        try remove(last.id)
    }

    public func checked(on board: MoveBoard, owner: UUID?, current: QuickRoom, revision: UUID) throws -> QuickRoom {
        guard self.revision == revision, accepts(board, owner: owner, current: current) else {
            throw PhotoTallyError.changed
        }
        guard !marks.isEmpty else { throw PhotoTallyError.empty }
        _ = try QuickRoomReview(draft, on: board)
        return draft
    }
}
