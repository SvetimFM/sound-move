import Foundation
import HomerContracts

/// A short-lived lookup. There is deliberately no initializer that accepts an
/// inventory, address, date window or household. No serialization or events.
public struct HouseholdCleanout: Sendable {
    public typealias Directory = CleanoutDirectory
    public typealias Key = Directory.Key
    public typealias ProductID = Directory.ProductID

    public enum Route: String, CaseIterable, Sendable {
        case ask, other, county
        public var title: Key {
            switch self {
            case .ask: .ask
            case .other: .other
            case .county: .county
            }
        }
    }

    public struct Slot: Sendable, Equatable {
        public let day: CalendarDate
        public let hours: Key
    }
    public struct Visit: Sendable, Identifiable {
        public let site: Directory.Site
        public let hours: Key
        public let next: Slot?
        public var id: String { site.id }
    }
    public enum Schedule: Sendable {
        case unavailable(Key)
        case posted(CalendarDate, [Visit])
    }

    public private(set) var spanish: Bool
    public private(set) var selected: Set<ProductID> = []
    public private(set) var reviewing = false
    public private(set) var day: CalendarDate?

    public init(spanish: Bool = false, today: CalendarDate? = Self.seattleDay()) {
        self.spanish = spanish
        self.day = today
    }

    public var words: Directory { Directory(spanish: spanish) }

    public mutating func toggle(_ item: ProductID) {
        guard !reviewing else { return }
        if !selected.insert(item).inserted { selected.remove(item) }
    }
    public mutating func changeLanguage() { spanish.toggle() }
    public mutating func review() { reviewing = !selected.isEmpty }
    public mutating func edit() { reviewing = false }
    public mutating func clear(today: CalendarDate? = Self.seattleDay()) {
        self = .init(spanish: spanish, today: today)
    }
    public mutating func choose(_ day: CalendarDate?) { self.day = day }

    public func products(_ route: Route) -> [Directory.Product] {
        Directory.products.filter { product in
            guard selected.contains(product.id) else { return false }
            switch product.path {
            case .ask: return route == .ask
            case .county: return route == .county
            default: return route == .other
            }
        }
    }
    public var mixed: Bool {
        let count = products(.county).count
        return count > 0 && count < selected.count
    }

    /// Resolve the civil day in Seattle even if the household is traveling.
    /// Missing zone data or an unusable clock must not silently pick a date.
    public static var seattle: Calendar? {
        guard let zone = TimeZone(identifier: "America/Los_Angeles") else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        return cal
    }

    public static func seattleDay(_ date: Date = Date()) -> CalendarDate? {
        guard date.timeIntervalSinceReferenceDate.isFinite, date > .distantPast, date < .distantFuture,
            let calendar = seattle
        else { return nil }
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = c.year, let month = c.month, let day = c.day else { return nil }
        let value = CalendarDate(year: year, month: month, day: day)
        return real(value) ? value : nil
    }

    private static func real(_ day: CalendarDate) -> Bool {
        (1000...9999).contains(day.year) && CalendarDateMath.isReal(day)
    }

    /// Noon avoids implicit conversions at a daylight-saving boundary.
    public static func noon(_ day: CalendarDate) -> Date? {
        guard real(day), let calendar = seattle else { return nil }
        return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))
    }
    public func display(_ day: CalendarDate) -> String {
        guard let calendar = Self.seattle, let noon = Self.noon(day) else { return day.description }
        let style = Date.FormatStyle(
            locale: Locale(identifier: spanish ? "es_MX" : "en_US"),
            calendar: calendar, timeZone: calendar.timeZone)
        return noon.formatted(style.weekday(.wide).day().month(.abbreviated).year())
    }
    public static func current(_ day: CalendarDate?) -> Bool {
        guard let day, real(day) else { return false }
        return Directory.checked.description <= day.description && day.description <= Directory.reviewBy.description
    }
    public func shifted(_ delta: Int, today: CalendarDate?) -> CalendarDate? {
        guard delta == 1 || delta == -1, let today, Self.current(today),
            let day, Self.real(day)
        else { return nil }
        let value = CalendarDateMath.addingDays(delta, to: day)
        guard value != day, Self.current(value), value.description >= today.description else { return nil }
        return value
    }

    /// The regular trash station and household program have different hours.
    /// This unbounded table is internal. A visible schedule always goes
    /// through the snapshot and past-date checks in schedule(today:).
    static func posted(_ site: Directory.Site, _ day: CalendarDate) -> Key {
        guard let cal = seattle, let noon = Self.noon(day) else { return .invalid }
        let weekday = cal.component(.weekday, from: noon) - 1
        if (day.month == 1 && day.day == 1) || (day.month == 12 && day.day == 25)
            || (site.seattle && day.month == 7 && day.day == 4)
            || (weekday == 4 && day.month == 11 && (22...28).contains(day.day))
        {
            return .holiday
        }
        guard site.days.indices.contains(weekday) else { return .invalid }
        switch site.days[weekday] {
        case 8: return .normal8
        case 9: return .normal9
        case 0: return .closed
        default: return .invalid
        }
    }

    private func visit(_ site: Directory.Site, on day: CalendarDate) -> Visit {
        let hours = Self.posted(site, day)
        var next: Slot?
        if hours == .holiday || hours == .closed {
            for step in 1...7 {
                let later = CalendarDateMath.addingDays(step, to: day)
                guard later != day, Self.current(later) else { break }
                let slot = Self.posted(site, later)
                if slot == .normal8 || slot == .normal9 {
                    next = Slot(day: later, hours: slot)
                    break
                }
            }
        }
        return Visit(site: site, hours: hours, next: next)
    }

    /// A call or an alternate return program on its own can never display a
    /// county trip. Also used to prepare any copy shown for explicit sharing.
    public func schedule(today: CalendarDate? = Self.seattleDay()) -> Schedule? {
        guard reviewing, !products(.county).isEmpty else { return nil }
        guard let today, Self.current(today) else { return .unavailable(.expired) }
        guard let day, Self.real(day) else { return .unavailable(.invalid) }
        guard day.description >= today.description else { return .unavailable(.past) }
        guard Self.current(day), Self.seattle != nil else { return .unavailable(.expired) }
        let visits = Directory.sites.map { visit($0, on: day) }
        guard visits.allSatisfy({ $0.hours != .invalid }) else { return .unavailable(.invalid) }
        return .posted(day, visits)
    }

    public func alternative(_ visit: Visit) -> String? {
        guard visit.hours == .closed || visit.hours == .holiday else { return nil }
        guard let next = visit.next else { return words[.wait] }
        return "\(words[.next]) · \(display(next.day)) · \(words[next.hours])"
    }

    public func report(today: CalendarDate? = Self.seattleDay()) -> String? {
        guard reviewing, !selected.isEmpty else { return nil }
        let text = words
        var lines = [
            "Sound Move · " + text[.place], text[.title], "", text[.emergency], text[.urgent], "",
            text[.help], Directory.phones[.county] ?? "", text[.hours],
        ]
        for group in Route.allCases {
            let items = products(group)
            guard !items.isEmpty else { continue }
            lines += ["", text[group.title]]
            if group == .county {
                if mixed { lines.append(text[.alt]) }
                lines.append(text[.locationsIntro])
            }
            for item in items {
                lines += ["", text[item.label]]
                if group == .other, let number = Directory.phones[item.path] {
                    lines += [text[item.path] + " · " + number]
                }
                lines.append(text[item.guidance])
            }
        }
        if let schedule = schedule(today: today) {
            lines += ["", text[.site], text[.timing]]
            switch schedule {
            case .unavailable(let reason): lines.append(text[reason])
            case .posted(let day, let visits):
                lines.append(display(day))
                for visit in visits {
                    lines += ["", visit.site.name, visit.site.address, text[visit.hours]]
                    if let next = alternative(visit) { lines.append(next) }
                }
            }
            lines += ["", text[.queue], text[.correction]]
        }
        if !products(.county).isEmpty || !products(.ask).isEmpty {
            lines += ["", text[.home], text[.access], text[.excludes]]
        }
        lines += [
            "", text[.say], text[.script], "", text[.household], text[.instructions], "",
            text[.checked] + " · " + display(Directory.checked),
            Directory.links[.locations] ?? "", Directory.links[.products] ?? "",
        ]
        return lines.joined(separator: "\n")
    }
}
