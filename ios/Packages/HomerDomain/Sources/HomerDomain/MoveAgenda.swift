import Foundation
import HomerContracts

extension AgendaRule {
    static func match(_ key: String) -> Self? {
        if let rule = rules[key] { return rule }
        if key.hasPrefix("reservation-review-") { return rules["reservation-review"] }
        let prefix = key.split(separator: "-", maxSplits: key.hasPrefix("plan-") ? 2 : 1)
        if prefix.count > 1 { return rules[prefix.dropLast().joined(separator: "-")] }
        return nil
    }

    func priority(days: Int, selected: Bool) -> Int {
        if name == "essentials", days > 1 { return Self.rules["before"]?.rank ?? rank }
        if name == "agreement", !selected { return (Self.rules["compare"]?.rank ?? rank) + 1 }
        return rank
    }
}

extension MoveTask {
    /// Stored dates and the starts of windows remain visible even after they
    /// pass. A preparation day belongs to Homer, not to a contract or provider.
    public var suggested: Bool { AgendaRule.match(id) != nil }

    public func timelineTiming(today: CalendarDate, reference: Bool = false) -> String {
        guard let due else { return "Date open" }
        if done { return dates(due) }
        if reference { return (suggested ? "Suggested · " : "") + dates(due) }
        if suggested {
            let timing = timing(today: today)
            return due.description < today.description ? timing : "Suggested · " + timing
        }
        let status: String
        switch CalendarDateMath.daysBetween(today, due) {
        case ..<0: status = (last ?? due).description >= today.description ? "Window open" : "Check date"
        case 0: status = "Today"
        case 1: status = "Tomorrow"
        default: return dates(due)
        }
        return status + " · " + dates(due)
    }

    private func dates(_ day: CalendarDate) -> String {
        let end = last ?? day
        return HumanDateFormatting.humanDateRange(from: day, to: end)
    }

    public var elevator: MoveBookingRecordedKind? {
        if id.hasPrefix("lift-delivery-") { return .elevatorDestination }
        if id == "access" || id.hasPrefix("lift-pickup-") { return .elevatorOrigin }
        return nil
    }
    public var opensDates: Bool { id.hasPrefix("plan-days-") }
    public var opensPlacement: Bool { id.hasPrefix("plan-place-") }
}

/// A permutation of the existing checklist. A mark still uses MoveTask's
/// own completion key. No editable or exportable date is generated here.
public struct MoveAgenda: Sendable {
    public struct Group: Identifiable, Sendable {
        public let id: AgendaSection
        public let rows: [MoveTask]

        /// The row's identity on screen. It changes with the section: a list that sees the same
        /// identity in a new section moves the old drawing, and a finished task kept its empty circle.
        public func place(_ task: String) -> String { "\(id.rawValue)/\(task)" }
    }

    public let active: Bool
    public let caption: String?
    public let dated: [MoveTask]
    public let completed: [MoveTask]
    public let firstAction: MovePrompt?
    let ranked: [Group]

    public func groups(chronological: Bool) -> [Group] {
        var groups = active && !chronological ? ranked : dated.isEmpty ? [] : [Group(id: .dated, rows: dated)]
        if !completed.isEmpty { groups.append(.init(id: .completed, rows: completed)) }
        return groups
    }

    public func place(_ task: String, chronological: Bool) -> String? {
        groups(chronological: chronological).first { $0.rows.contains { $0.id == task } }?.place(task)
    }

    /// Preserve position as a checklist shrinks. Undo follows its own
    /// freshly reopened row, including changes between date sections.
    public func focus(after task: MoveTask, previous: MoveAgenda, chronological: Bool) -> String? {
        let open = groups(chronological: chronological).filter { $0.id != .completed }.flatMap(\.rows)
        guard !open.isEmpty else { return completed.first(where: { $0.id == task.id })?.id }
        if task.done { return open.first(where: { $0.id == task.id })?.id }
        let old = previous.groups(chronological: chronological).flatMap(\.rows)
        guard let index = old.firstIndex(where: { $0.id == task.id }) else { return nil }
        return open[min(index, open.count - 1)].id
    }

    private struct Candidate {
        let task: MoveTask
        let rank: Int
        let topic: String
        var secondHome: Bool {
            task.id == "services-new" || task.id.hasSuffix("-delivery") || task.id.contains("-delivery-")
        }

        static func order(_ a: Candidate, _ b: Candidate) -> Bool {
            if a.rank != b.rank { return a.rank < b.rank }
            if a.task.due != b.task.due { return (a.task.due?.description ?? "") < (b.task.due?.description ?? "") }
            return !a.secondHome && b.secondHome
        }
    }

    init(tasks: [MoveTask], today: CalendarDate, pickup: DateWindow?, planning: Bool, conflict: Bool, selected: Bool) {
        let days = pickup.map { CalendarDateMath.daysBetween(today, $0.earliestOn) }
        let start = planning ? Self.countdown(window: pickup, days: days, today: today) : nil
        caption = start != nil && conflict ? "Check the dates first" : start
        dated = tasks.filter { !$0.done }
        completed = tasks.filter(\.done)
        guard planning else {
            active = false
            ranked = []
            firstAction = nil
            return
        }

        var buckets: [AgendaSection: [MoveTask]] = [:]
        var options: [Candidate] = []
        for task in dated {
            guard let day = task.due else {
                buckets[.open, default: []].append(task)
                continue
            }
            let until = CalendarDateMath.daysBetween(today, day)
            if let rule = AgendaRule.match(task.id) {
                if let days, start != nil, !conflict, until <= 1 {
                    options.append(
                        .init(task: task, rank: rule.priority(days: days, selected: selected), topic: rule.topic))
                } else {
                    buckets[until <= 1 ? .more : .later, default: []].append(task)
                }
            } else if (task.last ?? day).description < today.description {
                buckets[.earlier, default: []].append(task)
            } else if until <= 1 {
                buckets[.near, default: []].append(task)
            } else if until <= 7 {
                buckets[.week, default: []].append(task)
            } else {
                buckets[.later, default: []].append(task)
            }
        }
        var topics = Set<String>()
        for option in options.sorted(by: Candidate.order) {
            let top = topics.count < 3 && topics.insert(option.topic).inserted
            buckets[top ? .first : .more, default: []].append(option.task)
        }
        let near = buckets[.near] ?? []
        let cancellation = (near + (buckets[.week] ?? [])).first { $0.id.hasPrefix("cancel-") }
        active = start != nil || !near.isEmpty || cancellation != nil
        ranked = AgendaSection.allCases.compactMap { key in
            buckets[key].map { Group(id: key, rows: $0) }
        }
        firstAction = Self.focus(
            today: today, near: near, cancellation: cancellation, preparation: buckets[.first]?.first)
    }

    private static func countdown(window: DateWindow?, days: Int?, today: CalendarDate) -> String? {
        guard let days, let window, days <= 7, window.latestOn.description >= today.description else { return nil }
        if days < 0 { return "Inside the pickup window" }
        let exact = window.flexibility == .exact && window.earliestOn == window.latestOn
        let when = days == 0 ? "today" : days == 1 ? "tomorrow" : "in \(days) days"
        return (exact ? "Pickup " : "First possible pickup ") + when
    }

    private static func focus(today: CalendarDate, near: [MoveTask], cancellation: MoveTask?, preparation: MoveTask?)
        -> MovePrompt?
    {
        let due = near.first { !["pickup", "delivery", "receipts"].contains($0.id) }
        if let cancel = cancellation, (cancel.due?.description ?? "") <= (due?.due?.description ?? "z") {
            return .init(
                "Check the cancellation terms",
                cancel.timelineTiming(today: today) + ". Confirm the cutoff and method in the agreement.", .movers)
        }
        if let due {
            return .init(
                due.title, due.timelineTiming(today: today) + ". Confirm the time and any changes directly.",
                due.destination ?? .schedule)
        }
        guard let task = preparation, let rule = AgendaRule.match(task.id) else { return nil }
        return .init(task.title, rule.tip, task.destination ?? .schedule)
    }
}

extension MoveBoard {
    public func agenda(today: CalendarDate) -> MoveAgenda {
        MoveAgenda(
            tasks: schedule(today: today), today: today, pickup: pickup, planning: stage == .planning,
            conflict: stage == .planning && !conflicts.isEmpty, selected: selected != nil)
    }
}
