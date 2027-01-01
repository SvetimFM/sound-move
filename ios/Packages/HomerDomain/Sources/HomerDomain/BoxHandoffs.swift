import Foundation
import HomerContracts

public enum BoxHandoffError: LocalizedError, Equatable {
    case invalid, foreign, unknown, stale, duplicate, later, condition, held, empty
    public var errorDescription: String? {
        switch self {
        case .invalid: "Choose a handoff and who handled it before scanning."
        case .foreign: "That’s not a Homer box label."
        case .unknown: "This label doesn’t match a box in this move."
        case .stale: "The move or a carton changed. Nothing was recorded. Review the current boxes again."
        case .duplicate: "That handoff is already recorded for this box."
        case .later: "This box already has a later check. Review its record first."
        case .condition:
            "This box has a condition or loss report. Check it at the truck before recording another handoff."
        case .held: "This carton was kept off the load. Check its pickup record at the truck."
        case .empty: "Choose at least one box."
        }
    }
}

/// A batch is scoped to a single version of the move's stage and carrier.
/// Changing a label or the condition of a selected box invalidates it.
/// Neither reading the camera nor preparing the list generates an event.
public struct BoxHandoffIndex: Sendable {
    fileprivate struct Scope: Hashable, Sendable {
        let moveID: UUID
        let householdID: UUID
        let home: UUID
        let stage: UUID?
        let selection: UUID?
        let carrier: UUID?
    }

    public struct Row: Identifiable, Hashable, Sendable {
        fileprivate let box: BoxProjection
        public let line: LoadLine
        public var id: UUID { box.id }
        public var name: String { line.collision?.title ?? line.label }
        public var room: String { line.room }
        public var note: String? { box.contentsSummary }
        public var repeatedNumber: Bool { line.collision != nil }
        public var fragile: Bool { box.fragile }

        /// A scan cannot clear a report, put a withheld carton back on
        /// the shipment, or rewrite an earlier handoff. No assumptions
        /// about an earlier point are required to record a later one.
        public func problem(at point: BoxCustodyPoint) -> BoxHandoffError? {
            guard BoxCustodyPoint.allKnown.contains(point) else { return .invalid }
            if box.hasReached(point) { return .duplicate }
            if line.reviewSeparate { return .held }
            if line.issue != nil || line.deliveryNote?.value.status == .unchecked { return .condition }
            let arrived = line.received || box.hasReached(.opened) || box.hasReached(.delivered)
            switch point {
            case .packed:
                if line.loaded || arrived || box.hasReached(.unloaded) { return .later }
            case .loaded:
                if line.loaded { return .duplicate }
                if arrived || box.hasReached(.unloaded) { return .later }
            case .unloaded: if arrived { return .later }
            case .delivered: if arrived { return .later }
            case .opened: break
            case .unrecognized: return .invalid
            }
            return nil
        }
    }
    fileprivate let scope: Scope
    public var reviewIdentity: some Hashable { scope }
    private let entries: [UUID: Row]
    fileprivate let numbered: [Int: [Row]]
    public var householdID: UUID { scope.householdID }
    public var moveID: UUID { scope.moveID }
    public var homeID: UUID { scope.home }
    public subscript(id: UUID) -> Row? { entries[id] }

    public init(_ board: MoveBoard) {
        self.init(board, cargo: Reconciliation(board))
    }

    init(_ board: MoveBoard, cargo: Reconciliation) {
        let selection = board.entries.last {
            if case .movePlanSelected = $0.event { return true }
            return false
        }
        scope = Scope(
            moveID: board.move.id, householdID: board.move.householdId, home: board.move.originHomeId,
            stage: board.phases.last?.id, selection: selection?.streamId, carrier: board.selected?.id)
        let cartons = Dictionary(board.boxes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var items = [UUID: Row]()
        for line in cargo.lines where line.subject == .box {
            guard let box = cartons[line.id] else { continue }
            items[line.id] = Row(box: box, line: line)
        }
        entries = items
        numbered = Dictionary(grouping: items.values, by: { $0.box.number }).mapValues {
            $0.sorted { ($0.line.collision?.position ?? 0) < ($1.line.collision?.position ?? 0) }
        }
    }

    fileprivate func exactQR(_ text: String) throws -> Row {
        guard let id = BoxQRCode.decode(text) else { throw BoxHandoffError.foreign }
        guard let row = entries[id] else { throw BoxHandoffError.unknown }
        return row
    }
}

/// Only a complete number as printed on a Homer label. The screen
/// never pastes a mover sticker, a list of boxes or a QR into this field.
public struct CartonNumberMatch: Hashable, Sendable {
    fileprivate let scope: BoxHandoffIndex.Scope
    fileprivate let number: Int?
    public let rows: [BoxHandoffIndex.Row]
    public let prompt: String?

    public init(_ text: String, in index: BoxHandoffIndex) {
        scope = index.scope
        guard (1...4).contains(text.utf8.count), text.utf8.allSatisfy({ (48...57).contains($0) }),
              let n = Int(text), n > 0, text == String(n)
        else {
            number = nil
            rows = []
            prompt = text.isEmpty ? nil : "Use only the digits on a Homer label, from 1 to 9999. Leave out leading zeros."
            return
        }
        number = n
        rows = index.numbered[n] ?? []
        prompt = rows.isEmpty ? "No carton in this move has that number." : nil
    }

    /// Record order is not a physical clue. If the visible descriptions
    /// coincide, direct the resident to the individual record or QR label.
    public func distinguishable(_ row: BoxHandoffIndex.Row) -> Bool {
        guard rows.contains(row) else { return false }
        guard row.repeatedNumber else { return true }
        func normal(_ text: String) -> String {
            text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                         locale: Locale(identifier: "en_US_POSIX"))
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let room = normal(row.room)
        let description = normal(row.note ?? "")
        return !rows.contains { other in
            other.id != row.id && normal(other.room) == room && normal(other.note ?? "") == description
        }
    }
}

public struct BoxHandoffs: Sendable {
    public typealias Row = BoxHandoffIndex.Row
    private let scope: BoxHandoffIndex.Scope
    public let point: BoxCustodyPoint
    public let who: BoxCustodyRecordedWho
    public var moveID: UUID { scope.moveID }
    public var householdID: UUID { scope.householdID }
    public private(set) var rows = [Row]()
    private var chosen = Set<UUID>()
    private var comparisons = [UUID: CartonNumberMatch]()
    public var isEmpty: Bool { rows.isEmpty }

    public init(in index: BoxHandoffIndex, point: BoxCustodyPoint, who: BoxCustodyRecordedWho) throws {
        guard BoxCustodyPoint.allKnown.contains(point), BoxCustodyRecordedWho.allKnown.contains(who)
        else { throw BoxHandoffError.invalid }
        self.scope = index.scope
        self.point = point
        self.who = who
    }

    /// A camera can detect one tag many times. Only the first occurrence
    /// of an identity belongs to the list, even with repeated numbers.
    @discardableResult
    public mutating func collect(_ payload: String, in index: BoxHandoffIndex) throws -> Row? {
        guard index.scope == scope else { throw BoxHandoffError.stale }
        return try add(index.exactQR(payload))
    }

    @discardableResult
    public mutating func byHand(_ id: UUID, matched: Bool, in index: BoxHandoffIndex) throws -> Row? {
        guard index.scope == scope, let row = index[id] else { throw BoxHandoffError.stale }
        guard !row.repeatedNumber || matched else { throw BoxLabelError.confirm }
        return try add(row)
    }

    /// Number entry only prepares a list. A shared printed number must
    /// be distinguishable and physically matched before it can be added.
    @discardableResult
    public mutating func byNumber(
        _ row: Row, from review: CartonNumberMatch, matched: Bool, in index: BoxHandoffIndex
    ) throws -> Row? {
        guard scope == review.scope, scope == index.scope, let n = review.number,
              review.rows == index.numbered[n], review.rows.contains(row), isCurrent(in: index)
        else { throw BoxHandoffError.stale }
        guard review.distinguishable(row) else { throw BoxLabelError.confirm }
        let selected = try byHand(row.id, matched: matched, in: index)
        if selected != nil && row.repeatedNumber { comparisons[row.id] = review }
        return selected
    }

    public func contains(_ id: UUID) -> Bool { chosen.contains(id) }

    private mutating func add(_ row: Row) throws -> Row? {
        guard !chosen.contains(row.id) else { return nil }
        if let problem = row.problem(at: point) { throw problem }
        rows.append(row)
        chosen.insert(row.id)
        return row
    }
    public mutating func remove(_ id: UUID) {
        rows.removeAll { $0.id == id }
        chosen.remove(id)
        comparisons[id] = nil
    }

    public func isCurrent(in index: BoxHandoffIndex) -> Bool {
        guard index.scope == scope, rows.allSatisfy({ index[$0.id] == $0 }) else { return false }
        var checked = Set<Int>()
        for review in comparisons.values {
            guard let number = review.number else { return false }
            if checked.insert(number).inserted && index.numbered[number] != review.rows { return false }
        }
        return true
    }

    /// One check time at the person's confirmation. No GPS, raw QR
    /// payload, item observation or inferred prior handoff is written.
    public func events(on board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        guard !rows.isEmpty else { throw BoxHandoffError.empty }
        guard chosen.count == rows.count, isCurrent(in: BoxHandoffIndex(board)) else { throw BoxHandoffError.stale }
        return try rows.enumerated().map { position, row in
            if let problem = row.problem(at: point) { throw problem }
            return try BoxCommands.recordBoxCustody(
                householdId: householdID, boxId: row.id,
                custodyPoint: point, who: who, occurredAt: context.occurredAt, context: context.part(position))
        }
    }
}

/// Scope the reader before anyone taps the first carton. The camera may
/// still be waiting for permission when a different person, handoff or
/// stage takes over. Only a deliberate QR tap can offer an immediate save.
public struct BoxHandoffReader: Sendable {
    public enum Result: Sendable {
        case review(BoxHandoffs, added: String)
        case record(BoxHandoffs)
    }

    public private(set) var index: BoxHandoffIndex?
    public var flow = LabelScanFlow()
    public var point: BoxCustodyPoint {
        didSet { if oldValue != point { flow.pause() } }
    }
    public var who: BoxCustodyRecordedWho = .me {
        didSet { if oldValue != who { flow.pause() } }
    }
    public var collecting = false {
        didSet { if oldValue != collecting { flow.pause() } }
    }
    public var input: LabelScanFlow.Input { collecting ? .batch : .tapQR }

    public init(point: BoxCustodyPoint) {
        self.point = point
    }

    /// A sync acknowledgement or an edit to a different carton leaves
    /// the reader alone. A new stage or carrier ends this attempt even
    /// when the move later returns to an identical visible state.
    @discardableResult
    public mutating func refresh(_ next: BoxHandoffIndex?) -> Bool {
        let changed = index != nil && index?.scope != next?.scope
        if changed { flow.pause() }
        index = next
        return changed
    }

    public func read(
        _ payload: String, from source: LabelScanFlow.Input, attempt: UUID, addingTo pending: BoxHandoffs?
    ) throws -> Result? {
        guard flow.accepts(attempt, from: source, for: input), let index else { return nil }
        var selection: BoxHandoffs
        if let pending {
            guard collecting, pending.who == who, pending.point == point, pending.isCurrent(in: index)
            else { throw BoxHandoffError.stale }
            selection = pending
        } else {
            selection = try BoxHandoffs(in: index, point: point, who: who)
        }
        guard let row = try selection.collect(payload, in: index) else { return nil }
        switch source {
        case .batch: return .review(selection, added: row.name)
        case .tapQR: return .record(selection)
        case .sticker: return nil
        }
    }
}
