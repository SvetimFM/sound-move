import Foundation
import HomerContracts

/// An ephemeral routing aid for a single stop. A mailing city or a selected
/// transport method is never permission to use a street.
public struct StreetReview: Sendable, Equatable {
    public typealias Phrase = StreetWords.Phrase
    public var city: City
    public var equipment: Equipment
    public var space: Space

    public enum Clock: String, Sendable, CaseIterable { case zone, easels, box }
    public struct Plan: Sendable, Equatable {
        public let steps: [Phrase]
        public let links: [Phrase]
        public let calls: [Phrase]
        public let clock: Clock?
    }
    public init(city: City = .unsure, equipment: Equipment = .unsure, space: Space = .unsure) {
        self.city = city
        self.equipment = equipment
        self.space = space
    }
    public var path: Path {
        guard city == .inside else { return city == .outside ? .outside : .unsureCity }
        if space == .offStreet { return .driveway }
        if space == .restricted { return equipment == .container ? .restrictedBox : .restricted }
        switch equipment {
        case .car: return .passenger
        case .trailer: return .trailer
        case .unsure: return .ask
        case .container, .truck: break
        }
        if space == .paid { return equipment == .container ? .paidBox : .meter }
        if space == .unpaid { return equipment == .container ? .unpaidBox : .ordinary }
        return equipment == .container ? .needBoxSpace : .needSpace
    }

    public struct Times: Sendable, Equatable {
        public let status: Phrase?
        public var localStart: String?
        public var postTarget: String?
        public var application: String?
    }

    // Accept only an unambiguous civil minute in the named zone. Calendar's
    // default matching policy can silently skip a nonexistent local hour.
    public static let zone = TimeZone(identifier: "America/Los_Angeles")!
    private static let hour: TimeInterval = 3600
    private static func stamp(_ date: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents(in: zone, from: date)
        return String(format: "%04d-%02d-%02d %02d:%02d", c.year!, c.month!, c.day!, c.hour!, c.minute!)
    }
    private static func resolve(_ day: CalendarDate, _ time: String) -> Date? {
        guard (1900...2199).contains(day.year), (1...12).contains(day.month), (1...31).contains(day.day),
            time.utf8.count == 5, time.utf8.allSatisfy({ (48...57).contains($0) || $0 == 58 })
        else { return nil }
        let parts = time.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy({ $0.count == 2 }), let h = Int(parts[0]),
            let m = Int(parts[1]), (0...23).contains(h), (0...59).contains(m)
        else { return nil }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let wall = utc.date(from: .init(year: day.year, month: day.month, day: day.day, hour: h, minute: m))
        else { return nil }
        let offsets = Set(
            [-36.0, 0, 36].map {
                zone.secondsFromGMT(for: wall.addingTimeInterval($0 * hour))
            })
        let candidates = offsets.map { wall.addingTimeInterval(-TimeInterval($0)) }
            .filter { stamp($0) == "\(day.description) \(time)" }
        return candidates.count == 1 ? candidates.first : nil
    }

    public static func entry(_ value: String) -> String {
        guard value.utf8.count == 4, value.utf8.allSatisfy({ (48...57).contains($0) }) else { return value }
        return "\(value.prefix(2)):\(value.suffix(2))"
    }

    public static func timing(_ clock: Clock, day: CalendarDate?, time: String, now: Date) -> Times {
        if day == nil && time.isEmpty { return .init(status: .datesOpen) }
        guard now.timeIntervalSinceReferenceDate.isFinite, let day, let start = resolve(day, time)
        else { return .init(status: .clockError) }
        let hours = start.timeIntervalSince(now) / hour
        let status: Phrase?
        if hours <= 0 {
            status = .passed
        } else if hours <= 24 {
            status = .callNow
        } else if clock != .zone && hours <= 72 {
            status = .tight
        } else {
            status = nil
        }
        return .init(
            status: status, localStart: stamp(start),
            postTarget: clock == .zone ? nil : stamp(start.addingTimeInterval(-72 * hour)),
            application: stamp(start.addingTimeInterval(-24 * hour)))
    }

    /// For an all-day reminder allow for a midnight start and never move
    /// later than three calendar days in advance, even in the fall.
    public static func signReminder(_ day: CalendarDate?) -> CalendarDate? {
        guard let day else { return nil }
        guard let start = resolve(day, "00:00") else { return day.shifted(-4) }
        let target = CalendarDate.civil(start.addingTimeInterval(-72 * hour), zone: zone)
        let nominal = day.shifted(-3)
        return target.description < nominal.description ? target : nominal
    }
}
