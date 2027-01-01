import Foundation
import HomerContracts

public enum QuoteScheduleError: LocalizedError, Equatable {
    case incomplete, dates, single, order, page, stale, unchanged, waiting
    public var errorDescription: String? {
        switch self {
        case .incomplete: "Choose a date, enter both ends of a window, or leave this stop out."
        case .single: "For the same date, choose One day. A range needs a later end."
        case .dates: "Check both calendar dates. The last day must be on or after the first."
        case .order: "Pickup ends after delivery starts. Check both windows or leave an uncertain stop out."
        case .page: "Choose a page in this document or leave the page unlinked."
        case .stale: "The quote changed. Reopen it to check the latest answers."
        case .unchanged: "These choices are already saved."
        case .waiting: "Earlier decisions haven’t arrived. Check again after the household syncs."
        }
    }
}

/// No arbitrary text or model-supplied page can become a human correction.
public enum QuoteStopChange: Sendable, Hashable {
    case record(DateWindow, page: Int?)
    case omit
    public var window: DateWindow? {
        if case .record(let day, _) = self { return day }
        return nil
    }
    public var page: Int? {
        if case .record(_, let page) = self { return page }
        return nil
    }

    func entry(_ row: QuoteSchedule.Row, pages: Int) throws -> QuoteStopDecision {
        guard row.canEdit else { throw QuoteScheduleError.waiting }
        if let page, !(1...1000).contains(page) || page > pages { throw QuoteScheduleError.page }
        if let window, !QuoteSchedule.valid(window) { throw QuoteScheduleError.dates }
        if isRecorded(in: row) { throw QuoteScheduleError.unchanged }
        return .init(operation: self == .omit ? .omit : .record, window: window, page: page, basisIds: row.basis)
    }
    public func isRecorded(in row: QuoteSchedule.Row) -> Bool {
        switch self {
        case .omit: return row.state == .omitted
        case .record(let value, let page):
            return row.state == .recorded && row.selection?.value == value
                && row.chosenPages == (page.map { [$0] } ?? [])
        }
    }
}

/// Empty means keep the corresponding stop exactly as it is. An explicit
/// omit is stored and survives a new copy opening the document.
public struct QuoteScheduleEdit: Sendable, Hashable {
    public var pickup: QuoteStopChange?
    public var delivery: QuoteStopChange?
    public init(pickup: QuoteStopChange? = nil, delivery: QuoteStopChange? = nil) {
        self.pickup = pickup
        self.delivery = delivery
    }
    public subscript(_ stop: QuoteStop) -> QuoteStopChange? {
        get { stop == .pickup ? pickup : delivery }
        set { if stop == .pickup { pickup = newValue } else { delivery = newValue } }
    }
    public func preview(_ schedule: QuoteSchedule, pageCount: Int) throws -> QuoteSchedulePreview {
        guard pickup != nil || delivery != nil else { throw QuoteScheduleError.incomplete }
        // A form can include a stop that has not changed. Do not create
        // a new predecessor for it or block a correction to the other one.
        func changed(_ stop: QuoteStop) throws -> QuoteStopDecision? {
            guard let change = self[stop], !change.isRecorded(in: schedule[stop]) else { return nil }
            return try change.entry(schedule[stop], pages: pageCount)
        }
        let first = try changed(.pickup)
        let second = try changed(.delivery)
        guard first != nil || second != nil else { throw QuoteScheduleError.unchanged }
        let origin = first == nil ? schedule.pickup.selection?.value : first?.window
        let destination = second == nil ? schedule.delivery.selection?.value : second?.window
        guard QuoteSchedule.ordered(origin, destination) else { throw QuoteScheduleError.order }
        return .init(pickup: origin, delivery: destination, first: first, last: second)
    }
    public func isRecorded(in current: QuoteSchedule) -> Bool {
        guard pickup != nil || delivery != nil else { return false }
        return QuoteStop.allCases.allSatisfy { stop in
            guard let choice = self[stop] else { return true }
            return !current[stop].outOfOrder && choice.isRecorded(in: current[stop])
        }
    }
}
public struct QuoteSchedulePreview: Hashable, Sendable {
    public let pickup: DateWindow?
    public let delivery: DateWindow?
    let first: QuoteStopDecision?
    let last: QuoteStopDecision?
    public func changes(_ stop: QuoteStop) -> Bool { stop == .pickup ? first != nil : last != nil }
    public subscript(_ stop: QuoteStop) -> DateWindow? { stop == .pickup ? pickup : delivery }
}

extension QuoteSchedule {
    static func humanSource(_ document: UUID) -> Provenance {
        .init(
            source: .init(kind: .document, id: document.uuidString, locator: nil),
            extractor: .init(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
            confidence: nil)
    }
    static func hasHumanSource(_ envelope: EventEnvelope, document: UUID) -> Bool {
        // Require the same two witnesses written by scheduleEvent. A
        // purported approval from the model or another file is inert.
        let input = Provenance(
            source: .init(kind: .userInput, id: envelope.causationId.uuidString, locator: nil),
            extractor: .init(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
            confidence: nil)
        return envelope.actor.kind == .user && envelope.proposalId == nil
            && envelope.provenance == [input, humanSource(document)]
    }
}

extension QuoteReview {
    func scheduleEvent(_ edit: QuoteScheduleEdit, context: CommandContext) throws -> EventEnvelope {
        guard document.figureHistory.reading == readingID else { throw QuoteScheduleError.stale }
        let preview = try edit.preview(schedule, pageCount: document.pageCount)
        let change = QuoteScheduleReviewed(
            type: "quote.schedule_reviewed", documentId: document.id, readingId: readingID,
            pickup: preview.first, delivery: preview.last)
        let (human, action) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let event = try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: document.householdId,
            streamType: .document, streamId: document.id, event: .quoteScheduleReviewed(change),
            actor: human, provenance: action + [QuoteSchedule.humanSource(document.id)], proposalId: nil,
            context: context)
        guard let result = DocumentProjector.reduce(document, applying: event),
            edit.isRecorded(in: result.quoteSchedule)
        else {
            throw QuoteScheduleError.stale
        }
        return event
    }
}
