import Foundation
import HomerContracts

/// A stop in a written offer, separate from the dates the resident
/// actually agreed to or added to their plan.
public enum QuoteStop: String, CaseIterable, Sendable, Hashable, Identifiable {
    case pickup = "pickupWindow"
    case delivery = "deliveryWindow"

    public var id: String { rawValue }
    public var label: String { self == .pickup ? "Pickup" : "Delivery" }
    public var title: String { label + " window" }
    public var other: QuoteStop { self == .pickup ? .delivery : .pickup }
}

public struct QuoteSchedule: Hashable, Sendable {
    public struct Row: Hashable, Sendable, Identifiable {
        public enum State: Hashable, Sendable {
            case absent, held, earlierReading, earlierEdit, supported
            case recorded, omitted, conflict, waiting
        }
        public let stop: QuoteStop
        public let state: State
        /// Printed or proposed source. A person may name a different page.
        public let source: Span?
        public let alternatives: [QuoteStopAnswer]
        let basis: [UUID]
        let selection: SourcedDateWindow?
        public fileprivate(set) var outOfOrder = false
        public var id: String { stop.id }
        public var canEdit: Bool { state != .waiting && basis.count <= QuoteFigureHistory.maximumBasis }
        /// Only this value may enter an offer draft or comparison.
        public var checked: SourcedDateWindow? { outOfOrder ? nil : selection }
        public var chosenPages: [Int] { state == .recorded ? alternatives.first?.pages ?? [] : [] }
        public var markedPages: [Int] { Set(alternatives.flatMap(\.pages)).sorted() }
        public var needsReview: Bool {
            outOfOrder || ![.absent, .supported, .recorded, .omitted].contains(state)
        }
        public var label: String {
            if let value = selection?.value { return value.dates(showYear: true) }
            switch state {
            case .earlierEdit: return "Check an earlier edit"
            case .earlierReading: return "Check the original date"
            case .held: return "Check the full document"
            case .conflict: return "Different answers"
            case .waiting: return "Waiting for earlier changes"
            case .omitted: return "Left out by your household"
            case .absent, .supported, .recorded: return "No date read"
            }
        }
        public var explanation: String {
            if outOfOrder {
                return
                    "Pickup ends after delivery starts. Check both windows. Neither date goes into a draft until they fit."
            }
            switch state {
            case .supported:
                return "The printed line supports this window. Confirm it with the mover before making plans."
            case .earlierReading:
                return
                    "This reading has no complete check for this date. Check the day, year and any later changes in the original."
            case .earlierEdit:
                return
                    "An earlier edit needs checking against this reading. Check both ends of the window in the original."
            case .held:
                return
                    "Homer couldn’t verify this window. Check every page for changes, or ask the mover to confirm the dates in writing."
            case .absent:
                return "No date was read for this stop. Check the original or ask the mover for a written window."
            case .omitted:
                return "Your household left this date out of new drafts. You can add it after checking the original."
            case .recorded:
                return
                    "Your household recorded these dates for this quote. The original and your booked move are unchanged."
            case .conflict:
                return
                    "Household members saved different answers. Check the original and choose the current window together."
            case .waiting:
                return
                    "Some changes haven’t arrived together. Check again after the household syncs. This date stays out of drafts."
            }
        }
    }
    public let pickup: Row
    public let delivery: Row
    public var rows: [Row] { [pickup, delivery] }
    public subscript(_ stop: QuoteStop) -> Row { stop == .pickup ? pickup : delivery }

    static func ordered(_ pickup: DateWindow?, _ delivery: DateWindow?) -> Bool {
        guard let pickup, let delivery else { return true }
        return pickup.latestOn.description <= delivery.earliestOn.description
    }
    static func valid(_ window: DateWindow) -> Bool {
        let first = window.earliestOn
        let last = window.latestOn
        guard [first, last].allSatisfy({ (1900...2199).contains($0.year) && CalendarDateMath.isReal($0) }),
            first.description <= last.description
        else { return false }
        return window.flexibility == (first == last ? .exact : .flexible)
    }

    init(_ document: DocumentProjection, candidates: [Proposal.Candidate] = []) {
        let original = document.quoteExtraction
        let proof = document.kind == .quote ? document.figureAudit?.checkedSchedule(for: document) : nil
        func row(_ stop: QuoteStop, _ claim: SourcedDateWindow?, _ evidence: QuoteScheduleAudit.Outcome?) -> Row {
            let pending = candidates.first { $0.factPath == stop.id && !$0.verified }
            let position = claim?.span?.page ?? pending?.page
            let text = claim?.span?.quote ?? pending?.quote
            let source: Span?
            if let position, position >= 1, position <= document.pageCount, let text, !text.isEmpty,
                text.utf8.count <= 4096, ClassERedaction.redactClassE(text) == text
            {
                source = .init(page: position, quote: text)
            } else {
                source = nil
            }
            if let answer = document.figureHistory.resolution(stop, pageCount: document.pageCount) {
                let current = answer.state == .recorded ? answer.alternatives.first?.window : nil
                return .init(
                    stop: stop, state: answer.state, source: source, alternatives: answer.alternatives,
                    basis: answer.basis, selection: current.map { .init(value: $0, span: nil) })
            }
            let state: Row.State
            if document.confirmedFacts[stop.id] != nil {
                state = .earlierEdit
            } else if evidence == .supported && source != nil && claim != nil {
                state = .supported
            } else if evidence == .held || pending != nil {
                state = .held
            } else if claim != nil {
                state = .earlierReading
            } else {
                state = .absent
            }
            return .init(
                stop: stop, state: state, source: source, alternatives: [], basis: [],
                selection: state == .supported ? claim : nil)
        }
        var first = row(.pickup, original?.pickupWindow, proof?.pickup)
        var last = row(.delivery, original?.deliveryWindow, proof?.delivery)
        if !Self.ordered(first.selection?.value, last.selection?.value) {
            first.outOfOrder = true
            last.outOfOrder = true
        }
        pickup = first
        delivery = last
    }
}

extension DocumentProjection {
    public var quoteSchedule: QuoteSchedule { .init(self) }
}

extension QuoteReview {
    public var schedule: QuoteSchedule { .init(document, candidates: proposal?.candidates ?? []) }
}
