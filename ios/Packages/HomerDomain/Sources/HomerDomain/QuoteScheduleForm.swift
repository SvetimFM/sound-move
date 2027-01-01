import Foundation
import HomerContracts

/// Calendar controls are explicit. A date displayed by the picker is not
/// a selection until the person uses it. No clock, OCR or guessed year
/// initializes this state.
public struct QuoteStopForm: Hashable, Sendable {
    public enum Mode: String, Hashable, Sendable, CaseIterable, Identifiable {
        case keep, day, range, omit
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .keep: "Leave unchanged"
            case .day: "One day"
            case .range: "Date range"
            case .omit: "Leave out of drafts"
            }
        }
    }
    public enum End: String, Sendable, Hashable {
        case first, last
    }

    public private(set) var mode: Mode = .keep
    public private(set) var first: CalendarDate?
    public private(set) var last: CalendarDate?
    public private(set) var page: Int?
    public init() {}

    public mutating func choose(_ option: Mode) {
        guard mode != option else { return }
        // Keep the day someone chose when switching between an exact day
        // and a range. A former endpoint and page never carry over.
        if option == .keep || option == .omit { first = nil }
        last = nil
        page = nil
        mode = option
    }
    public mutating func use(_ value: DateWindow) {
        // Only a deliberate selection can copy a prior typed answer.
        // Even then the reference page must be chosen separately.
        guard QuoteSchedule.valid(value) else { return }
        mode = value.earliestOn == value.latestOn ? .day : .range
        first = value.earliestOn
        last = mode == .range ? value.latestOn : nil
        page = nil
    }
    public mutating func choose(_ date: CalendarDate, for end: End) {
        switch (mode, end) {
        case (.day, .first), (.range, .first): first = date
        case (.range, .last): last = date
        default: return
        }
        page = nil
    }
    public mutating func attach(_ chosen: Int?) {
        guard mode == .day || mode == .range else { return }
        page = chosen
    }
    public func value() throws -> QuoteStopChange? {
        switch mode {
        case .keep: return nil
        case .omit: return .omit
        case .day, .range:
            guard let first, let through = (mode == .day ? first : last) else { throw QuoteScheduleError.incomplete }
            let value = DateWindow(earliestOn: first, latestOn: through, flexibility: mode == .day ? .exact : .flexible)
            if mode == .range && first == through { throw QuoteScheduleError.single }
            guard QuoteSchedule.valid(value) else { throw QuoteScheduleError.dates }
            return .record(value, page: page)
        }
    }
}

public struct QuoteScheduleForm: Hashable, Sendable {
    private var origin = QuoteStopForm()
    private var destination = QuoteStopForm()
    public init() {}
    public var hasChanges: Bool { origin.mode != .keep || destination.mode != .keep }
    public subscript(_ stop: QuoteStop) -> QuoteStopForm {
        get { stop == .pickup ? origin : destination }
        set { if stop == .pickup { origin = newValue } else { destination = newValue } }
    }
    public func edit() throws -> QuoteScheduleEdit {
        try .init(pickup: origin.value(), delivery: destination.value())
    }
    public func preview(in review: QuoteReview) throws -> QuoteSchedulePreview {
        try edit().preview(review.schedule, pageCount: review.document.pageCount)
    }
}
