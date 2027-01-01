import Foundation
import HomerContracts

/// One distinct answer, with any pages people actually selected. Dates
/// on a person's copy are independent of the old machine highlight.
public struct QuoteStopAnswer: Sendable, Hashable, Identifiable {
    public let window: DateWindow?
    public let pages: [Int]
    public var id: String { window?.dates(showYear: true) ?? "omitted" }
    public var label: String { window?.dates(showYear: true) ?? "Leave this stop out" }
}

/// Date decisions share the existing document and reading history. Only
/// the IDs of still-active answers travel in a new decision. Replay must
/// also have the answers behind those IDs. This keeps a long sequence
/// of ordinary edits linear in size, including when made offline.
struct QuoteScheduleHistory: Sendable, Codable, Hashable {
    private struct Entry: Sendable, Codable, Hashable {
        let id: UUID
        let reading: UUID?
        let choice: QuoteStopDecision?
        var replaces: [UUID] { choice?.basisIds ?? [] }
    }
    struct Result {
        let state: QuoteSchedule.Row.State
        let alternatives: [QuoteStopAnswer]
        let basis: [UUID]
        static var waiting: Self { .init(state: .waiting, alternatives: [], basis: []) }
    }
    private var entries: [String: [Entry]] = [:]

    mutating func legacy(_ stop: QuoteStop, id: UUID) {
        guard entries[stop.id]?.contains(where: { $0.id == id }) != true else { return }
        // No need to retain the text again. It is neither a date nor
        // evidence that someone meant to leave out an earlier answer.
        entries[stop.id, default: []].append(.init(id: id, reading: nil, choice: nil))
    }

    mutating func apply(_ change: QuoteScheduleReviewed, id: UUID, pageCount: Int) -> Bool {
        guard change.type == "quote.schedule_reviewed", id != change.readingId,
            change.pickup != nil || change.delivery != nil,
            !entries.values.contains(where: { $0.contains(where: { $0.id == id }) })
        else { return false }
        for row in [change.pickup, change.delivery].compactMap({ $0 }) {
            guard row.valid(pageCount: pageCount), !row.basisIds.contains(id),
                !row.basisIds.contains(change.readingId)
            else { return false }
        }
        guard QuoteSchedule.ordered(change.pickup?.window, change.delivery?.window) else { return false }
        // Validate both before writing either. A missing stop in this
        // event leaves the independent history of that stop untouched.
        if let row = change.pickup {
            entries[QuoteStop.pickup.id, default: []].append(.init(id: id, reading: change.readingId, choice: row))
        }
        if let row = change.delivery {
            entries[QuoteStop.delivery.id, default: []].append(.init(id: id, reading: change.readingId, choice: row))
        }
        return true
    }

    func resolve(_ stop: QuoteStop, reading: UUID?, known: Set<UUID>, pageCount: Int) -> Result? {
        guard let rows = entries[stop.id], !rows.isEmpty else { return nil }
        guard let reading else { return .waiting }
        let ids = Set(rows.map(\.id))
        guard ids.count == rows.count else { return .waiting }
        var parents = [UUID: [UUID]]()
        var pending = [UUID: Int]()
        var replaced = Set<UUID>()
        var roots = [UUID]()
        for row in rows {
            if let source = row.reading {
                guard known.contains(source), row.choice?.valid(pageCount: pageCount) == true else { return .waiting }
            } else if row.choice != nil {
                return .waiting
            }
            let basis = row.replaces
            pending[row.id] = basis.count
            if basis.isEmpty { roots.append(row.id) }
            for id in basis {
                guard ids.contains(id) else { return .waiting }
                parents[id, default: []].append(row.id)
                replaced.insert(id)
            }
        }
        // Check the whole graph. A last-looking answer cannot mask a
        // missing predecessor or a cycle, even on an unrelated branch.
        var removed = 0
        while let root = roots.popLast() {
            removed += 1
            for next in parents[root] ?? [] {
                pending[next, default: 0] -= 1
                if pending[next] == 0 { roots.append(next) }
            }
        }
        guard removed == rows.count else { return .waiting }
        let active = rows.filter { !replaced.contains($0.id) }
        let basis = QuoteFigureHistory.sorted(ids.subtracting(replaced))
        var answers = [DateWindow?: Set<Int>]()
        for row in active {
            guard let choice = row.choice else { continue }
            var pages = answers[choice.window] ?? []
            if let page = choice.page { pages.insert(page) }
            answers[choice.window] = pages
        }
        let alternatives = answers.map { QuoteStopAnswer(window: $0.key, pages: $0.value.sorted()) }.sorted {
            $0.id < $1.id
        }
        let state: QuoteSchedule.Row.State
        if active.contains(where: { $0.reading != reading }) {
            state = .earlierEdit
        } else if alternatives.count != 1 {
            state = .conflict
        } else if alternatives[0].window == nil {
            state = .omitted
        } else {
            state = .recorded
        }
        return .init(state: state, alternatives: alternatives, basis: basis)
    }
}

extension QuoteStopDecision {
    func valid(pageCount: Int) -> Bool {
        guard basisIds.count <= QuoteFigureHistory.maximumBasis,
            basisIds == QuoteFigureHistory.sorted(Set(basisIds))
        else { return false }
        switch operation {
        case .omit: return window == nil && page == nil
        case .record:
            guard let window, QuoteSchedule.valid(window) else { return false }
            if let page { return page >= 1 && page <= pageCount && page <= 1000 }
            return true
        case .unrecognized: return false
        }
    }
}
