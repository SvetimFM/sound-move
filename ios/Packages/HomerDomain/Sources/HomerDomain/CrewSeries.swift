import Foundation
import HomerContracts

public typealias CrewVersion = MoveRecord<MoveShiftRecorded>

/// Every edit names all reviewed heads. A clock reading, cloud receipt
/// or network arrival order must never decide between two offline edits.
public struct CrewSeries: Identifiable, Sendable {
    public let id: UUID
    public let moveID: UUID
    public let householdID: UUID
    public let versions: [CrewVersion]
    public let heads: [CrewVersion]
    public let hasRoot: Bool
    public var incomplete: Bool { heads.isEmpty }
    public var includesGuide: Bool { versions.contains(where: \.fromGuide) }
    public var conflict: Bool { heads.count > 1 }
    public var current: CrewVersion? { heads.count == 1 ? heads.first : nil }
    public var open: Bool { current?.value.shift.finished == false }

    fileprivate init(id: UUID, move: MoveProjection, rows: [CrewVersion]) {
        self.id = id
        householdID = move.householdId
        moveID = move.id
        versions = rows
        hasRoot = rows.contains { $0.id == id && $0.value.seriesId == nil }
        heads = RevisionOrder.heads(
            rows, root: id,
            valid: {
                $0.value.type == "move.shift_recorded" && (try? $0.value.shift.checkLog()) != nil
            }, owner: { $0.value.seriesId }, parents: { $0.value.previousIds })
    }
}

enum RevisionOrder {
    static func heads<Row: Identifiable>(
        _ rows: [Row], root: UUID, valid: (Row) -> Bool,
        owner: (Row) -> UUID?, parents references: (Row) -> [UUID]
    ) -> [Row] where Row.ID == UUID {
        // Walk the version graph once. A parent may arrive after its child.
        // Withhold the entire calculation while any path remains unresolved.
        var children = [UUID: [UUID]]()
        var incoming = [UUID: Int]()
        for row in rows {
            let parents = references(row)
            guard valid(row),
                parents.count <= 3000, Set(parents).count == parents.count,
                row.id == root
                    ? owner(row) == nil && parents.isEmpty : owner(row) == root && !parents.isEmpty,
                incoming.updateValue(parents.count, forKey: row.id) == nil
            else { return [] }
            for id in parents { children[id, default: []].append(row.id) }
        }
        guard incoming[root] == 0 else { return [] }
        var ready = [root]
        var visited = 0
        while let id = ready.popLast() {
            visited += 1
            for child in children[id] ?? [] {
                guard let count = incoming[child], count > 0 else { return [] }
                incoming[child] = count - 1
                if count == 1 { ready.append(child) }
            }
        }
        guard visited == rows.count else { return [] }
        return rows.filter { children[$0.id] == nil }
    }

}

extension CrewSeries {
    public func matches(_ board: MoveBoard) -> Bool { (try? requireCurrent(board)) != nil }

    func requireCurrent(_ board: MoveBoard) throws {
        // A new server acknowledgement alone does not change a reading.
        guard board.move.id == moveID, board.move.householdId == householdID,
            let latest = board.crewLogs.first(where: { $0.id == id }),
            latest.versions.elementsEqual(versions, by: { $0.id == $1.id && $0.value == $1.value })
        else { throw CrewError.stale }
    }

    public var title: String {
        guard let log = current?.value.shift, let start = log.marks.first?.moment else {
            return conflict ? "Review competing edits" : "Check incomplete history"
        }
        return "\(log.part.label) · \(start.day) · \(start.time)"
    }
}

extension EventEnvelope {
    var crewOwner: UUID? {
        guard case .moveShiftRecorded(let record) = event else { return nil }
        return record.seriesId ?? streamId
    }
}

extension MoveBoard {
    public var crewLogs: [CrewSeries] {
        var groups = [UUID: [CrewVersion]]()
        var order = [UUID]()
        for event in entries {
            guard case .moveShiftRecorded(let record) = event.event, let owner = event.crewOwner else { continue }
            if groups[owner] == nil { order.append(owner) }
            groups[owner, default: []].append(.init(event, record))
        }
        return order.reversed().map { CrewSeries(id: $0, move: move, rows: groups[$0] ?? []) }
    }

    public func crewID(for entry: UUID) -> UUID? { entries.first(where: { $0.streamId == entry })?.crewOwner }
}

extension MoveBoard {
    /// Match the numbered version in the picker. Two revisions can have
    /// the same seller and price and still carry different terms.
    public func crewOffer(_ id: UUID?) -> String {
        guard let id, let index = offers.firstIndex(where: { $0.id == id }) else { return offerLabel(id) }
        return "\(index+1) · \(offerLabel(id)) · \(offers[index].occurredAt.formatted())"
    }
}

/// A review is local to one exact group of competing records and their
/// visible offer links. Opening a disclosure is not an acknowledgement.
public struct CrewResolution: Sendable {
    public struct Key: Hashable, Sendable {
        let heads: [CrewVersion]
        let linked: [Offer]
        let numbers: [Int]
    }

    public let series: CrewSeries
    public let key: Key
    public let differences: [String]
    public private(set) var reviewed = Set<UUID>()

    public init(_ series: CrewSeries, in board: MoveBoard) {
        self.series = series
        let offerIDs = Set(series.heads.compactMap { $0.value.shift.offerId })
        let numbers = board.offers.indices.filter { offerIDs.contains(board.offers[$0].id) }
        key = Key(heads: series.heads, linked: numbers.map { board.offers[$0] }, numbers: numbers)
        let logs = series.heads.map(\.value.shift)
        var differences = [String]()
        if let sample = logs.first {
            func compare<T: Equatable>(_ title: String, _ path: KeyPath<CrewShift, T>) {
                if logs.dropFirst().contains(where: { $0[keyPath: path] != sample[keyPath: path] }) {
                    differences.append(title)
                }
            }
            compare("Part of the job", \.part)
            compare("Linked offer", \.offerId)
            compare("Time marks", \.marks)
            compare("Earlier readings", \.retired)
            compare("Time rule", \.bill.recording)
            compare("Increment", \.bill.increment)
            compare("Minimum", \.bill.minimum)
            compare("Outside travel", \.bill.outside)
            compare("Driving", \.bill.drive)
            compare("Waiting", \.bill.wait)
            compare("Who the rate covers", \.bill.basis)
            compare("Hourly rate", \.bill.rate)
            compare("Worker count", \.bill.workers)
            compare("Crew size changed", \.bill.varies)
            compare("Time on bill", \.bill.chargedMinutes)
            compare("Base charge on bill", \.bill.chargedAmount)
        }
        self.differences = differences
    }

    public mutating func acknowledge(_ version: UUID, _ value: Bool) {
        guard series.heads.contains(where: { $0.id == version }) else { return }
        if value { reviewed.insert(version) } else { reviewed.remove(version) }
    }
    public var ready: Bool { series.conflict && reviewed.count == series.heads.count }
}

public enum CrewCommand: Sendable {
    case start(CrewStamp, part: CrewShiftPart = .wholeMove)
    case edit(CrewSeries, CrewChange)
    case reuse(CrewSeries, rate: CrewRate, terms: CrewBill, checked: Bool)
    case choose(CrewResolution, version: UUID)
    case erase(CrewSeries)

    func record(in board: MoveBoard, id: inout UUID) throws -> HomerEvent {
        let shift: CrewShift
        let previous: CrewSeries?
        switch self {
        case .start(let stamp, let part):
            guard board.crewLogs.count < 30 else { throw CrewError.shifts }
            previous = nil
            shift = try CrewShift.start(stamp, part: part)
        case .edit(let snapshot, let change):
            try snapshot.requireCurrent(board)
            guard !snapshot.incomplete else { throw CrewError.incomplete }
            guard let version = snapshot.current else { throw CrewError.conflicting }
            shift = try version.value.shift.applying(change)
            if case .details = change, let offer = shift.offerId,
                !board.offers.contains(where: { $0.id == offer && $0.value.kind != .proposed })
            {
                throw CrewError.offer
            }
            guard shift != version.value.shift else { throw CrewError.noChange }
            previous = snapshot
        case .reuse(let snapshot, let rate, let terms, let checked):
            try snapshot.requireCurrent(board)
            guard checked else { throw CrewError.checkRate }
            guard let log = snapshot.current?.value.shift, rate.matches(terms),
                board.crewRates(for: log).contains(rate)
            else { throw CrewError.changedRate }
            shift = try log.applying(.details(log.part, offer: log.offerId, terms: terms))
            previous = snapshot
        case .choose(let review, let version):
            let snapshot = review.series
            try snapshot.requireCurrent(board)
            guard review.key == CrewResolution(snapshot, in: board).key else { throw CrewError.stale }
            guard review.ready else { throw CrewError.conflicting }
            guard snapshot.conflict, let selected = snapshot.heads.first(where: { $0.id == version }) else {
                throw CrewError.stale
            }
            shift = selected.value.shift
            previous = snapshot
        case .erase(let snapshot):
            try snapshot.requireCurrent(board)
            guard snapshot.hasRoot else { throw CrewError.incomplete }
            id = snapshot.id
            return .subjectDeleted(.init(type: "subject.deleted", subjectType: .moveEntry, subjectId: id))
        }
        return .moveShiftRecorded(
            .init(
                type: "move.shift_recorded", moveId: board.move.id,
                seriesId: previous?.id, previousIds: previous?.heads.map(\.id) ?? [], shift: shift))
    }
}
