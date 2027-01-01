import Foundation
import HomerContracts

public enum DateChangeError: LocalizedError, Equatable {
    case message, stale, unchanged, conflict, review
    public var errorDescription: String? {
        switch self {
        case .message: "Paste a shorter part of the message with just the date lines."
        case .stale: "Your plan changed. Reopen the date review to compare with the latest dates."
        case .unchanged: "Choose a new pickup or delivery date first."
        case .conflict: "Choose between the competing dates in Timeline first."
        case .review: "Check the revised dates and the conflicts before updating your plan."
        }
    }
}

extension DateWindow {
    public var completeDates: String {
        if earliestOn == latestOn { return earliestOn.description }
        return earliestOn.description + " through " + latestOn.description
    }
}

/// Only the facts on which this decision depends. Checking off a task while
/// the form is open must not make the user start again.
private struct DateSnapshot: Equatable, Sendable {
    let move: MoveProjection
    let phase: MoveStageChangedStage
    let plan: MovePlanSelected?
    let route: RouteRevision
    let offerID: UUID?
    let pickup: DateWindow?
    let delivery: DateWindow?
    let homes: [Address?]
    let appointments: [UUID]
    let reservations: [UUID]
    let requirements: UUID?

    init(_ board: MoveBoard) {
        move = board.move
        phase = board.stage
        plan = board.plan
        route = board.routeRevision
        offerID = board.selected?.id
        pickup = board.pickup
        delivery = board.delivery
        homes = [board.origin?.address, board.destination?.address]
        appointments = board.bookings.map(\.id)
        reservations = board.reservations.map(\.id)
        requirements = board.requirements?.id
    }
}

public struct DatePreview: Equatable, Sendable {
    public struct Change: Equatable, Sendable, Identifiable {
        public let kind: MoveBookingRecordedKind
        public let old: DateWindow?
        public let new: DateWindow
        public let hint: DateHint?
        public let offerID: UUID?
        public var id: String { kind.rawValue }
    }
    fileprivate let snapshot: DateSnapshot
    fileprivate let revision: UInt
    public let pickup: DateWindow?
    public let delivery: DateWindow?
    public let changes: [Change]
    public let conflicts: [String]
    public let continuing: [String]

    /// No vendor inbox, street address, item names or building labels.
    public var reply: String {
        var text = ["Hello, thanks for the proposed schedule."]
        for change in changes {
            let kind = change.kind.label.lowercased()
            if let old = change.old {
                text.append("Can you keep \(kind) at \(old.completeDates) instead of \(change.new.completeDates)?")
            } else {
                text.append("Can you confirm an alternative to \(kind) at \(change.new.completeDates)?")
            }
        }
        if !conflicts.isEmpty {
            text.append("I need to check the impact on other arrangements before accepting a change.")
        }
        text.append(
            "Please confirm pickup, delivery, and any change to the total in writing before updating the booking. Thank you."
        )
        return text.joined(separator: "\n\n")
    }
}

public struct DateAlternative: Equatable, Sendable, Identifiable {
    public let date: CalendarDate
    public let offset: Int
    public let selected: Bool
    public let conflicts: [String]
    public let continuing: [String]
    public var id: String { date.description }

    public var direction: String {
        let days = abs(offset)
        return "\(days) " + (days == 1 ? "day" : "days") + (offset < 0 ? " earlier" : " later")
    }
}

public struct DateChange: Sendable {
    private let snapshot: DateSnapshot
    public var moveID: UUID { snapshot.move.id }
    public var currentPickup: DateWindow? { snapshot.pickup }
    public var currentDelivery: DateWindow? { snapshot.delivery }

    /// A proposal only covers a hand-entered value until it is dismissed.
    /// Editing that date directly permanently drops its source association.
    private struct Draft: Sendable {
        var manual: DateWindow?
        var suggestion: DateHint?
        var fromOffer = false
        var window: DateWindow? { suggestion?.window ?? manual }
    }
    private var start: Draft
    private var end: Draft
    private var revision: UInt = 0
    public var pickup: DateWindow? {
        get { start.window }
        set {
            start = Draft(manual: newValue)
            revision &+= 1
        }
    }
    public var delivery: DateWindow? {
        get { end.window }
        set {
            end = Draft(manual: newValue)
            revision &+= 1
        }
    }
    public private(set) var questions: [WeekdayChange] = []
    private let offerID: UUID?

    public init(_ board: MoveBoard, from offer: Offer? = nil) {
        snapshot = .init(board)
        start = .init(manual: offer?.value.terms.pickup, fromOffer: offer != nil)
        end = .init(manual: offer?.value.terms.delivery, fromOffer: offer != nil)
        offerID = offer?.id
    }

    public func read(_ text: String) throws -> DateMessage {
        try DateMessage(text, pickup: currentPickup, delivery: currentDelivery)
    }

    public var hasMessage: Bool { start.suggestion != nil || end.suggestion != nil || !questions.isEmpty }

    public mutating func discardMessage() {
        guard hasMessage else { return }
        questions = []
        start.suggestion = nil
        end.suggestion = nil
        revision &+= 1
    }

    public func usesSuggestion(for kind: MoveBookingRecordedKind) -> Bool {
        switch kind {
        case .pickup: start.suggestion != nil
        case .delivery: end.suggestion != nil
        default: false
        }
    }

    public mutating func undoSuggestion(for kind: MoveBookingRecordedKind) {
        guard usesSuggestion(for: kind) else { return }
        if kind == .pickup { start.suggestion = nil } else { end.suggestion = nil }
        revision &+= 1
    }

    public mutating func use(_ message: DateMessage) {
        let hints = message.hints.filter { candidate in
            guard let day = candidate.relatedDay else { return true }
            let current = candidate.kind == .pickup ? currentPickup : currentDelivery
            return current?.flexibility == .exact && current?.earliestOn == day && current?.latestOn == day
        }
        questions = message.questions.filter { question in
            let current = question.kind == .pickup ? currentPickup : currentDelivery
            return current?.flexibility == .exact && current?.earliestOn == question.current
                && current?.latestOn == question.current
        }
        start.suggestion = hints.first { $0.kind == .pickup }
        end.suggestion = hints.first { $0.kind == .delivery }
        revision &+= 1
    }

    public mutating func choose(_ date: CalendarDate, for question: WeekdayChange) throws {
        guard questions.contains(question), let hint = question.hint(for: date) else { throw DateChangeError.review }
        if question.kind == .pickup { start.suggestion = hint } else { end.suggestion = hint }
        revision &+= 1
    }

    private func validate(_ board: MoveBoard) throws {
        guard snapshot == DateSnapshot(board), offerID == nil || board.offers.contains(where: { $0.id == offerID })
        else { throw DateChangeError.stale }
        guard board.competingDates.isEmpty else { throw DateChangeError.conflict }
    }

    private func impact(_ board: MoveBoard, first: DateWindow?, last: DateWindow?) -> (
        added: [String], continuing: [String]
    ) {
        let previous = Set(board.currentIssues.map(\.id))
        let overrides = first?.earliestOn != currentPickup?.earliestOn || first?.latestOn != currentPickup?.latestOn
        let warnings = board.planningIssues(pickup: first, delivery: last, overridesPickup: overrides)
        let added = ScheduleIssue.messages(warnings.filter { !previous.contains($0.id) })
        let existing = ScheduleIssue.messages(warnings.filter { previous.contains($0.id) })
        return (added, existing.filter { !added.contains($0) })
    }

    /// Allow comparison even if an alternative would put delivery before pickup.
    /// The final preview and commit check chronology independently.
    public func alternatives(for question: WeekdayChange, on board: MoveBoard) throws -> [DateAlternative] {
        try validate(board)
        guard questions.contains(question) else { throw DateChangeError.review }
        return try question.choices.map { date in
            guard let hint = question.hint(for: date) else { throw DateChangeError.review }
            let isPickup = question.kind == .pickup
            let first = isPickup ? hint.window : pickup ?? currentPickup
            let last = isPickup ? delivery ?? currentDelivery : hint.window
            let result = impact(board, first: first, last: last)
            return .init(
                date: date, offset: CalendarDateMath.daysBetween(question.current, date),
                selected: (isPickup ? start : end).suggestion == hint,
                conflicts: result.added, continuing: result.continuing)
        }
    }

    public func preview(_ board: MoveBoard) throws -> DatePreview {
        try validate(board)
        var rows: [DatePreview.Change] = []
        for (kind, before, draft) in [
            (MoveBookingRecordedKind.pickup, currentPickup, start),
            (.delivery, currentDelivery, end),
        ] {
            guard let revised = draft.window,
                revised.earliestOn != before?.earliestOn || revised.latestOn != before?.latestOn
            else { continue }
            guard CalendarDateMath.daysBetween(revised.earliestOn, revised.latestOn) >= 0 else {
                throw MoveInputError.dates
            }
            rows.append(
                .init(
                    kind: kind, old: before, new: revised, hint: draft.suggestion,
                    offerID: draft.fromOffer && draft.suggestion == nil ? offerID : nil))
        }
        guard !rows.isEmpty else { throw DateChangeError.unchanged }
        let first = pickup ?? currentPickup
        let last = delivery ?? currentDelivery
        if let start = first?.earliestOn, let end = last?.latestOn, CalendarDateMath.daysBetween(start, end) < 0 {
            throw MoveInputError.dates
        }
        let result = impact(board, first: first, last: last)
        return .init(
            snapshot: snapshot, revision: revision, pickup: first, delivery: last, changes: rows,
            conflicts: result.added,
            continuing: result.continuing)
    }

    public func events(on board: MoveBoard, reviewed: DatePreview, context: CommandContext) throws -> [EventEnvelope] {
        let actual = try preview(board)
        guard actual == reviewed else { throw DateChangeError.review }
        return try actual.changes.enumerated().map { index, change in
            let previous = board.bookings.last { $0.value.kind == change.kind }?.id
            let start = change.new.earliestOn
            let end = change.new.latestOn
            let anchor: DateChangeSource?
            if let hint = change.hint {
                anchor = .message(hint)
            } else if let offerID = change.offerID {
                anchor = .offer(offerID)
            } else {
                anchor = nil
            }
            return try board.record(
                .book(
                    change.kind, "Planned " + change.kind.label.lowercased(), start, end,
                    replaces: previous, source: anchor), context: context.part(index))
        }
    }
}

public enum DateChangeSource: Sendable {
    case message(DateHint)
    case offer(UUID)

    func provenance(
        on board: MoveBoard, kind: MoveBookingRecordedKind, start: CalendarDate, end: CalendarDate,
        context: CommandContext
    ) throws -> Provenance {
        let id: String
        let section: String
        let source: SourceRefKind
        let task: String
        switch self {
        case .message(let hint):
            guard hint.kind == kind, start == hint.window.earliestOn, end == hint.window.latestOn,
                (1...40_001).contains(hint.line)
            else { throw MoveInputError.reference }
            if let day = hint.relatedDay {
                let current = kind == .pickup ? board.pickup : board.delivery
                guard current?.flexibility == .exact, current?.earliestOn == day, current?.latestOn == day else {
                    throw MoveInputError.reference
                }
            }
            id = context.commandId.uuidString
            source = .userInput
            section = "Date message · \(hint.explanation)"
            task = "date_message"
        case .offer(let offerID):
            guard let offer = board.offers.first(where: { $0.id == offerID }), [.pickup, .delivery].contains(kind)
            else {
                throw MoveInputError.reference
            }
            let window = kind == .pickup ? offer.value.terms.pickup : offer.value.terms.delivery
            guard window?.earliestOn == start, window?.latestOn == end else { throw MoveInputError.reference }
            id = offerID.uuidString
            section = kind.label
            source = .derived
            task = "offer_dates"
        }
        return .init(
            source: .init(
                kind: source, id: id,
                locator: .init(
                    page: nil, section: section, quote: nil,
                    charStart: nil, charEnd: nil, frameMs: nil, boundingBox: nil)),
            extractor: .init(kind: .rule, task: task, taskVersion: "1", model: nil, promptVersion: nil, runId: nil),
            confidence: nil)
    }
}

extension MoveBoard {
    /// Older quote-draft APIs accept a MoveProjection. Use the active planning
    /// date in new correspondence without changing the original move entry.
    public var plannedMove: MoveProjection {
        .init(
            id: move.id, householdId: move.householdId, originHomeId: move.originHomeId,
            destinationHomeId: move.destinationHomeId, dateWindow: pickup, captureIntent: move.captureIntent)
    }
}
