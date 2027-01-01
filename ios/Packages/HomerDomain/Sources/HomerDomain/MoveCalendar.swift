import CryptoKit
import Foundation
import HomerContracts

/// A private, all-day iCalendar snapshot. No EventKit permission, calendar reads,
/// attendees, locations, embedded URLs or silent alarms. The user explicitly shares it.
public struct MoveCalendar: Sendable {
    public struct Event: Sendable, Identifiable, Hashable {
        public let id: String
        public let title: String
        public let start: CalendarDate
        public let last: CalendarDate
    }

    public let events: [Event]
    public let earlier: Int
    public let excludedInvalid: Int
    public let excludedUndated: Int
    public let blocked: Bool
    public let hasConflicts: Bool
    public let excludedPast: Int

    /// Ephemeral comparison value. The sheet holds this while someone checks
    /// the file. A change of household, day or available titles needs a fresh review.
    public struct Review: Sendable, Equatable {
        fileprivate struct Row: Sendable, Equatable {
            let event: Event
            let label: String
            let earlier: Bool
        }
        private let moveID: UUID
        private let householdID: UUID
        private let today: CalendarDate
        fileprivate let blocked: Bool
        fileprivate let conflicts: Bool
        fileprivate var rows: [Row] = []
        fileprivate var undated = 0
        fileprivate var invalid = 0

        public init(board: MoveBoard, today: CalendarDate) {
            moveID = board.move.id
            householdID = board.move.householdId
            self.today = today
            blocked = !board.competingDates.isEmpty
            conflicts = !board.conflicts.isEmpty
            guard !blocked else { return }
            let bookings = Dictionary(board.bookings.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var services = [String: String]()
            for record in board.reservations {
                let kind = record.value.terms.kind
                let key = record.id.uuidString
                services["reservation-start-" + key] = kind.startLabel
                services["reservation-end-" + key] = kind.endLabel
                services["reservation-review-" + key] = "Check service charges and protection"
            }
            for task in board.schedule(today: today) where !task.done {
                guard let due = task.due else {
                    undated += 1
                    continue
                }
                let booking = task.bookingID.flatMap { bookings[$0] }
                // A proposed service window and the pickup or delivery it
                // supplies can span several days without a separate booking.
                let last = task.last ?? booking?.value.endOn ?? due
                guard CalendarDateMath.isReal(due), CalendarDateMath.isReal(last),
                    CalendarDateMath.daysBetween(due, last) >= 0, CalendarDateMath.isReal(last.shifted(1))
                else {
                    invalid += 1
                    continue
                }
                let generic = MoveCalendar.generic(task, booking: booking, services: services)
                let label = ClassERedaction.redactClassE(task.title)
                // Use a repeatable UID without putting raw record IDs in a shared calendar.
                let data = Data((moveID.uuidString + "|" + task.id).utf8)
                let uid = SHA256.hash(data: data).prefix(16).map { String(format: "%02x", $0) }.joined()
                let event = Event(
                    id: uid + "@homer.invalid", title: "Move · " + MoveCalendar.singleLine(generic),
                    start: due, last: last)
                rows.append(
                    .init(
                        event: event, label: "Move · " + MoveCalendar.singleLine(label),
                        earlier: CalendarDateMath.daysBetween(today, last) < 0))
            }
        }
    }

    public init(board: MoveBoard, today: CalendarDate, includeLabels: Bool = false, includeEarlier: Bool = false) {
        self.init(
            review: Review(board: board, today: today), includeLabels: includeLabels, includeEarlier: includeEarlier)
    }

    public init(review: Review, includeLabels: Bool = false, includeEarlier: Bool = false) {
        blocked = review.blocked
        hasConflicts = review.conflicts
        earlier = review.rows.count(where: \.earlier)
        excludedPast = includeEarlier ? 0 : earlier
        excludedInvalid = review.invalid
        excludedUndated = review.undated
        events = review.rows.compactMap { row in
            if row.earlier && !includeEarlier { return nil }
            let entry = row.event
            guard includeLabels else { return entry }
            return Event(id: entry.id, title: row.label, start: entry.start, last: entry.last)
        }
    }

    /// Only static copy and allowlisted service/side labels enter a generic file.
    /// A new task may contain private text. Give it a safe title until reviewed.
    private static func generic(
        _ task: MoveTask, booking: Booking?, services: [String: String]
    ) -> String {
        if let booking { return booking.value.kind.label }
        if let label = services[task.id] { return label }
        if let home = task.utility?.home { return home.taskTitle }
        if let stop = task.street {
            let whereAt = stop.side.rawValue
            if task.id.hasPrefix("post-") {
                return (stop.container ? "Check container notice at " : "Check sign timing at ") + whereAt
            }
            return "Check parking and placement at " + whereAt
        }
        switch task.id {
        case "essentials": return "Set aside essentials"
        case "address": return "Update mailing address"
        case "compare", "transport", "access", "reuse", "supplies", "before",
            "pickup", "delivery", "receipts", "unpack", "warranties":
            return task.title
        case _ where task.id.hasPrefix("agreement-"): return "Check the final agreement"
        case _ where task.id.hasPrefix("cancel-"): return "Review the cancellation deadline"
        case _ where task.id.hasPrefix("check-"): return "Check mover registration"
        case _ where task.id.hasPrefix("lead-survey-"): return "Mover survey"
        case _ where task.id.hasPrefix("lead-follow-"): return "Follow up with a company"
        case _ where task.id.hasPrefix("care-"): return "Home maintenance"
        case _ where task.id.hasPrefix("warranty-"): return "Check a warranty"
        case _ where task.id.hasPrefix("pack-"): return "Pack a room"
        case _ where task.id.hasPrefix("lift-"), _ where task.id.hasPrefix("truck-"):
            return task.title
        case _ where task.id.hasPrefix("plan-load-"): return "Check loading help"
        case _ where task.id.hasPrefix("plan-pack-"): return "Confirm packing arrangements"
        case _ where task.id.hasPrefix("plan-days-"): return "Confirm moving dates"
        case _ where task.id.hasPrefix("plan-place-"): return "Check container space"
        case _ where task.id.hasPrefix("plan-driver-"): return "Confirm driver"
        case _ where task.id.hasPrefix("plan-vehicle-"): return "Check vehicle"
        default: return "Review moving arrangements"
        }
    }

    public func export(now: Date) -> Data {
        guard !events.isEmpty, !blocked else { return Data() }
        var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Homer//Moving checklist//EN", "CALSCALE:GREGORIAN"]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let stamp = formatter.string(from: now)
        func date(_ day: CalendarDate) -> String { day.description.replacingOccurrences(of: "-", with: "") }
        for event in events {
            let summary = event.title.replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: ";", with: "\\;")
            // DTEND is exclusive. Always do this in civil days, including DST transitions.
            lines += [
                "BEGIN:VEVENT", "UID:" + event.id, "DTSTAMP:" + stamp, "CLASS:PRIVATE", "TRANSP:TRANSPARENT",
                "DTSTART;VALUE=DATE:" + date(event.start), "DTEND;VALUE=DATE:" + date(event.last.shifted(1)),
                "SUMMARY:" + summary, "END:VEVENT",
            ]
        }
        lines.append("END:VCALENDAR")
        return Data((lines.map(Self.fold).joined(separator: "\r\n") + "\r\n").utf8)
    }

    private static func singleLine(_ value: String) -> String {
        value.components(separatedBy: CharacterSet.controlCharacters.union(.newlines)).joined(separator: " ")
    }

    /// RFC 5545 limits each physical line to 75 octets, counting the continuation space.
    static func fold(_ value: String) -> String {
        var line = ""
        var width = 0
        for scalar in value.unicodeScalars {
            let size = scalar.utf8.count
            if width + size > 75 {
                line += "\r\n "
                width = 1
            }
            line.unicodeScalars.append(scalar)
            width += size
        }
        return line
    }
}
