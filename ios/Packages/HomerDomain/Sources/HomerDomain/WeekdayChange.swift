import Foundation
import HomerContracts

/// The sender did not supply the calendar date. Offer the two adjacent
/// occurrences explicitly and leave the original date alone by default.
public struct WeekdayChange: Equatable, Sendable, Identifiable {
    public let kind: MoveBookingRecordedKind
    public let current: CalendarDate
    public let requested: String
    public let choices: [CalendarDate]
    public let line: Int
    public var id: String { kind.rawValue }

    /// A weekday and a service are the only borrowed facts. Never include
    /// private dates, building notes or other lines from the sender.
    public var clarification: String {
        "Which \(requested) did you mean for \(kind.label.lowercased())? Please include the full date, year and arrival window. Please leave the booking unchanged until I confirm in writing."
    }

    private static let days = DateVocabulary.days
    private static func pair(_ text: String) -> (Int, Int)? {
        let parts = text.lowercased().components(separatedBy: " ")
        guard parts.count == 4, parts[0] == "from", parts[2] == "to",
            let from = days.firstIndex(of: parts[1]), let to = days.firstIndex(of: parts[3]), from != to
        else { return nil }
        return (from, to)
    }

    static func supported(_ value: String) -> Bool { pair(value) != nil }

    init?(_ text: String, kind: MoveBookingRecordedKind, reference: DateWindow?, line: Int) {
        guard let reference, reference.flexibility == .exact, reference.earliestOn == reference.latestOn,
            (1900...2199).contains(reference.earliestOn.year), let (from, to) = Self.pair(text)
        else { return nil }
        let day = reference.earliestOn
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard calendar.component(.weekday, from: day.noon(zone: .gmt)) == from + 1 else { return nil }
        let delta = (to - from + 7) % 7
        self.kind = kind
        current = day
        requested = Self.days[to].capitalized
        choices = [day.shifted(delta - 7), day.shifted(delta)].filter { (1900...2199).contains($0.year) }
        self.line = line
    }

    func hint(for date: CalendarDate) -> DateHint? {
        guard choices.contains(date) else { return nil }
        return .init(
            kind: kind, window: .init(earliestOn: date, latestOn: date, flexibility: .exact), line: line,
            inferredYear: false, confirmedWeekday: true, relatedDay: current)
    }
}
