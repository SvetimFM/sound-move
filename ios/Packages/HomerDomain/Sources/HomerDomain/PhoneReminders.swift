import CryptoKit
import Foundation
import HomerContracts

/// Explicit per-move choices for this device, never stored as events.
public struct PhoneReminderOptions: Hashable, Sendable {
    public var service: Bool
    public var warranty: Bool
    public var timeline: Bool

    public init(service: Bool = false, warranty: Bool = false, timeline: Bool = false) {
        self.service = service
        self.warranty = warranty
        self.timeline = timeline
    }

    public var active: Bool { service || warranty || timeline }
}

/// This is the boundary between household projections and the local alert
/// scheduler. Neither the task text nor the inventory crosses it.
public struct PhoneReminderDates: Equatable, Sendable {
    public let days: Set<CalendarDate>
    public let waitingForDates: Bool

    public init(_ board: MoveBoard, options: PhoneReminderOptions, today: CalendarDate) {
        var available = Set<CalendarDate>()
        let care = Set(board.bookings.filter { $0.value.kind == .homeCare }.map(\.id))
        let uncertain = !board.competingDates.isEmpty
        var paused = false
        for task in board.schedule(today: today) where !task.done {
            guard let due = task.due, CalendarDateMath.isReal(due) else { continue }
            if task.id.hasPrefix("warranty-") {
                guard options.warranty else { continue }
                available.insert(due.shifted(-30))
            } else if task.id.hasPrefix("care-") {
                guard options.service else { continue }
            } else {
                let atHome = task.bookingID.map(care.contains) == true
                guard atHome ? options.service : options.timeline else { continue }
                // Unresolved offline booking alternatives suppress dependent
                // dates. A warranty or an item's own care date is independent.
                guard !uncertain else { paused = true; continue }
            }
            available.insert(due)
        }
        days = available
        waitingForDates = paused
    }
}

/// A single, nonrepeating reminder per day across all opted-in moves.
/// Reopening the app in a different zone replaces rather than duplicates it.
public struct PhoneNotice: Equatable, Sendable, Identifiable {
    public static let prefix = "homer.checklist."
    public static let title = "Sound Move"
    public static let body = "Open your checklist to see what’s coming up."
    public static let hour = 9
    public let id: String
    public let day: CalendarDate
    public let zone: TimeZone

    public var components: DateComponents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return DateComponents(calendar: calendar, timeZone: zone, year: day.year, month: day.month,
                              day: day.day, hour: Self.hour, minute: 0, second: 0)
    }

    fileprivate init?(day: CalendarDate, household: UUID, now: Date, zone: TimeZone) {
        self.day = day
        self.zone = zone
        let material = "1|\(household.uuidString)|\(day)|\(Self.hour)|\(zone.identifier)"
        id = Self.prefix + SHA256.hash(data: Data(material.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        guard CalendarDateMath.isReal(day), let date = components.date, date > now,
              CalendarDate.civil(date, zone: zone) == day,
              components.calendar?.component(.hour, from: date) == Self.hour else { return nil }
    }
}

public struct PhoneReminderPlan: Equatable, Sendable {
    /// A conservative product limit shared across all moves. Never displace
    /// another feature's notifications to fit the next checklist reminder.
    public static let budget = 45
    public let next: [PhoneNotice]
    public let deferred: Int
    public let elapsed: Int

    public init(days: Set<CalendarDate>, household: UUID, now: Date, zone: TimeZone, otherPending: Int = 0) {
        let limit = Self.budget - min(Self.budget, max(0, otherPending))
        let possible = days.filter(CalendarDateMath.isReal).sorted { $0.description < $1.description }
            .compactMap { PhoneNotice(day: $0, household: household, now: now, zone: zone) }
        next = Array(possible.prefix(limit))
        deferred = possible.count - next.count
        elapsed = days.count - possible.count
    }
}
