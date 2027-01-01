import Foundation
import HomerContracts

public enum OvernightError: LocalizedError, Equatable {
    case stale, incomplete

    public var errorDescription: String? { message(spanish: false) }
    public func message(spanish: Bool) -> String {
        OvernightWords(spanish: spanish)(self == .stale ? .stale : .needs)
    }
}

/// Inclusive ends of a possible wait, counted in civil nights. No carrier
/// arrival time, elapsed hours, inferred deadlines or assumed delivery day.
public struct OvernightGap: Equatable, Sendable {
    public let title: OvernightWords.Phrase
    public let first: CalendarDate?
    public let last: CalendarDate?
    public let nights: Int?

    public init(pickup: DateWindow?, delivery: DateWindow?, concern: Bool) {
        let start = pickup?.earliestOn
        let end = delivery?.latestOn
        let conflict: Bool
        if let start, let opening = delivery?.earliestOn {
            conflict = CalendarDateMath.daysBetween(start, opening) < 0
        } else {
            conflict = false
        }
        if !concern, !conflict, let start, let end, CalendarDateMath.isReal(start),
            CalendarDateMath.isReal(end), CalendarDateMath.daysBetween(start, end) >= 0
        {
            first = start
            last = end
            let span = CalendarDateMath.daysBetween(start, end)
            nights = span
            title = span == 0 ? .same : span == 1 ? .single : .many
        } else {
            title = (concern || conflict || (start != nil && end != nil)) ? .checkDays : .openDays
            nights = nil
            first = nil
            last = nil
        }
    }

    public func heading(_ words: OvernightWords) -> String {
        words(title).replacingOccurrences(of: "#", with: nights.map(String.init) ?? "")
    }
    public var detail: OvernightWords.Phrase {
        switch title {
        case .openDays: .openNote
        case .checkDays: .conflictNote
        default: .basis
        }
    }
}

public enum OvernightStep: String, CaseIterable, Sendable, Identifiable {
    case bag, leave, night
    public var id: String { rawValue }
    public var title: OvernightWords.Phrase {
        switch self {
        case .bag: .bag
        case .leave: .leave
        case .night: .night
        }
    }
    public var intro: OvernightWords.Phrase {
        switch self {
        case .bag: .bagLead
        case .leave: .leaveLead
        case .night: .nightLead
        }
    }
    public var prompts: [OvernightWords.Phrase] {
        switch self {
        case .bag: OvernightWords.bag
        case .leave: OvernightWords.leave
        case .night: OvernightWords.night
        }
    }
    public static func first(_ stage: MoveStageChangedStage?) -> Self {
        switch stage {
        case .pickup: .leave
        case .transit, .delivery, .closed: .night
        default: .bag
        }
    }
}

public enum OvernightMethod: String, CaseIterable, Identifiable, Sendable {
    case unknown, professional
    case selfMove = "self_move"
    case rental, container
    public var id: String { rawValue }
    public var title: OvernightWords.Phrase {
        switch self {
        case .unknown: .pickUnknown
        case .professional: .pickMover
        case .selfMove: .pickSelf
        case .rental: .pickRent
        case .container: .pickBox
        }
    }
    public var prompts: [OvernightWords.Phrase] {
        switch self {
        case .unknown: OvernightWords.unknown
        case .professional: OvernightWords.professional
        case .selfMove: OvernightWords.selfMove
        case .rental: OvernightWords.rental
        case .container: OvernightWords.container
        }
    }
}

public struct OvernightRoom: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let name: String

    static func origin(_ board: MoveBoard) -> [Self] {
        // MoveBoard has already scoped these to the origin in this household.
        // Two original rooms may have the same display label and different IDs.
        board.rooms.compactMap { room in
            let name = room.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            return Self(id: room.id, name: ClassERedaction.redactClassE(name))
        }
    }
}

/// A save request deliberately has no switches or individual answers.
/// Its only output is one generic completion against a reviewed journey.
public struct OvernightSave: Sendable {
    public let household: UUID
    public let move: UUID
    private let stage: MoveStageChangedStage
    private let key: String
    private let rooms: [OvernightRoom]
    private let previous: UUID?

    private static func latest(_ entries: [EventEnvelope], key: String) -> UUID? {
        entries.last(where: { entry in
            guard case .moveTaskChanged(let value) = entry.event else { return false }
            return key == value.key || value.key == OvernightReminder.task
        })?.id
    }

    fileprivate init(_ board: MoveBoard, _ reminder: OvernightReminder, rooms: [OvernightRoom]) {
        move = board.move.id
        household = board.move.householdId
        stage = board.stage
        key = reminder.completion
        previous = Self.latest(board.entries, key: key)
        self.rooms = rooms
    }
    func payload(in board: MoveBoard) throws -> MoveTaskChanged {
        guard move == board.move.id, household == board.move.householdId,
            stage != .closed, stage == board.stage, rooms == OvernightRoom.origin(board),
            previous == Self.latest(board.entries, key: key)
        else { throw OvernightError.stale }
        let current = OvernightReminder(board)
        guard key == current.completion, !current.done else { throw OvernightError.stale }
        return .init(type: "move.task_changed", moveId: move, key: key, done: true)
    }
}

/// Ephemeral, local UI state. No serialization, analytics or free-text inputs.
/// Build room and shipment facts once when the sheet opens.
public struct OvernightReview: Sendable {
    public typealias Word = OvernightWords.Phrase
    public enum Focus: Hashable, Sendable {
        case question(Word)
        case room(UUID)
    }
    public var spanish: Bool
    public var step: OvernightStep
    public let rooms: [OvernightRoom]
    public let gap: OvernightGap
    public let cargo: CargoCount?
    public let route: MoveRoute
    public let canChooseMethod: Bool
    public let previouslyDone: Bool
    public private(set) var method: OvernightMethod
    public private(set) var page = 0
    private let basis: OvernightSave?
    private var checks: Set<Word> = []
    private var checkedRooms: Set<UUID> = []

    public init(in board: MoveBoard? = nil, step: OvernightStep? = nil, spanish: Bool = false) {
        self.spanish = spanish
        self.step = step ?? .first(board?.stage)
        route = board?.route ?? .unknown
        let mode = board?.plan?.method.rawValue ?? ""
        method = OvernightMethod(rawValue: mode) ?? .unknown
        canChooseMethod = method == .unknown
        gap = .init(pickup: board?.pickup, delivery: board?.delivery, concern: board?.conflicts.isEmpty == false)
        let rows = board.map(OvernightRoom.origin) ?? []
        rooms = rows
        if let board {
            let lines = Reconciliation(board).lines
            cargo = lines.isEmpty ? nil : CargoCount(lines)
            let reminder = OvernightReminder(board)
            previouslyDone = reminder.done && board.stage != .closed
            basis = reminder.done || board.stage == .closed ? nil : OvernightSave(board, reminder, rooms: rows)
        } else {
            cargo = nil
            previouslyDone = false
            basis = nil
        }
    }

    public var words: OvernightWords { .init(spanish: spanish) }
    public var canSave: Bool { basis != nil }
    public var privacy: Word { previouslyDone ? .already : canSave ? .clear : .temporary }
    public var ready: Bool { canSave && step == .bag && OvernightWords.bag.allSatisfy { checks.contains($0) } }
    public func request() throws -> OvernightSave {
        guard let basis else { throw OvernightError.stale }
        guard ready else { throw OvernightError.incomplete }
        return basis
    }
    public mutating func choose(_ mode: OvernightMethod) {
        guard canChooseMethod, step == .leave, mode != method else { return }
        checks.subtract(method.prompts)
        method = mode
    }
    public var guidance: Word? {
        guard method == .professional else { return nil }
        switch route {
        case .washington: return .washington
        case .interstate: return .interstate
        default: return .unsure
        }
    }
    public var sources: [Word] {
        switch guidance {
        case .washington: [.stateEstimate, .stateGuide]
        case .interstate: [.federal]
        default: []
        }
    }
    public func prompts(_ group: OvernightStep) -> [Word] {
        group == .leave ? method.prompts + group.prompts : group.prompts
    }
    public func progress(_ group: OvernightStep) -> (done: Int, total: Int) {
        let questions = prompts(group)
        let completed = questions.filter { checks.contains($0) }.count
        if group != .leave { return (completed, questions.count) }
        return (completed + checkedRooms.count, questions.count + rooms.count)
    }
    public func checked(_ key: Focus) -> Bool {
        switch key {
        case .question(let word): checks.contains(word)
        case .room(let id): checkedRooms.contains(id)
        }
    }
    public mutating func set(_ key: Focus, checked: Bool) {
        switch key {
        case .question(let question):
            guard prompts(step).contains(question) else { return }
            if checked { checks.insert(question) } else { checks.remove(question) }
        case .room(let room):
            guard step == .leave, visibleRooms.contains(where: { $0.id == room }) else { return }
            if checked { checkedRooms.insert(room) } else { checkedRooms.remove(room) }
        }
    }

    private static let pageSize = 8
    public var pageCount: Int { (rooms.count + Self.pageSize - 1) / Self.pageSize }
    public var visibleRooms: ArraySlice<OvernightRoom> {
        rooms.dropFirst(page * Self.pageSize).prefix(Self.pageSize)
    }
    public mutating func turn(_ next: Int) {
        guard step == .leave, next >= 0, next < pageCount else { return }
        page = next
    }
    public mutating func firstUnchecked() -> Focus? {
        if let key = prompts(step).first(where: { !checks.contains($0) }) { return .question(key) }
        guard step == .leave, let at = rooms.firstIndex(where: { !checkedRooms.contains($0.id) })
        else { return nil }
        page = at / Self.pageSize
        return .room(rooms[at].id)
    }

    public var counts: [(Word, Int)] {
        guard let cargo else { return [] }
        let pending: [(Word, Int)]
        switch step {
        case .bag: return []
        case .leave: pending = [(.pending, cargo.total - cargo.loaded)]
        case .night: pending = [(.waiting, cargo.unchecked), (.reported, cargo.missing)]
        }
        return pending + [(.kept, cargo.withheld)]
            + (cargo.separateConflicts == 0 ? [] : [(.conflict, cargo.separateConflicts)])
    }
}
