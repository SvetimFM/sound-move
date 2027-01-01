import Foundation
import HomerContracts

public enum CrewError: LocalizedError, Equatable, Sendable {
    case date, offset, gap, repeated, single, future, first, sameTime, order, sameActivity, ended, long
    case checkRate, changedRate
    case marks, prior, stale, clock, duration, bill, offer, shifts, conflicting, incomplete, noChange

    public var errorDescription: String? {
        switch self {
        case .date: "Use a real date and 24-hour time, like 2027-01-08 and 09:05. Keep to 2000–2099."
        case .offset: "Use the UTC offset where the reading was taken, like −08:00 or +05:45. Use +00:00 for UTC."
        case .gap: "Seattle clocks skipped this minute. Check the time before saving."
        case .repeated: "This Seattle time occurred twice. Choose the first or second occurrence."
        case .single: "This clock time occurred once. Choose Seattle time without a first or second occurrence."
        case .future: "This mark is later than the device clock. Check the day and time zone."
        case .first: "Start with work or a drive. To remove the only mark, erase the log."
        case .sameTime: "There’s already a mark at this minute. Correct that mark or enter a different minute."
        case .order:
            "Check the sequence. Use Add missed time for an earlier mark. A correction must stay between its neighbors."
        case .sameActivity: "That activity is already in progress. Check the marks on either side."
        case .ended: "Finish must be the last mark. Undo the finish to continue this log."
        case .long: "Keep one log within 24 elapsed hours. Check the date before starting another log."
        case .marks: "Keep up to 64 marks, including the finish, and 64 earlier readings in one log."
        case .prior: "Review the earlier reading. Only a manual correction can replace a mark."
        case .stale: "This log changed. Reopen it and review the latest marks before saving."
        case .clock: "Check the clock reading, its source and the time it was entered."
        case .duration: "Enter whole minutes, 3:30 or 3.5 h. Use an exact whole minute up to 10,080."
        case .bill: "Check the minutes, written terms and base time charge. Remove inputs from a previous rule."
        case .offer: "The linked offer is no longer available. Review the paperwork and choose a version or no link."
        case .shifts: "Keep up to 30 crew logs on a move."
        case .conflicting: "There are competing edits. Compare all versions and choose the one to continue."
        case .incomplete:
            "Part of the history is missing or inconsistent. Check sync and the original time records before comparing."
        case .checkRate: "Check the rate, time rule and minimum against the written terms for this shift."
        case .changedRate: "This worksheet or move changed. Return to the log and review a current rate."
        case .noChange: "This is the same reading. Change the time or activity before saving."
        }
    }
}

/// A wall reading and an explicit offset form a single instant. A device
/// time zone change never rewrites the wall times in an older record.
public struct CrewMoment: Equatable, Sendable {
    public let minute: Int
    public let offset: Int
    static let minutes = 15_778_080...68_374_079
    private static let pacific = TimeZone(identifier: "America/Los_Angeles")

    public init(minute: Int, offset: Int) throws {
        guard Self.minutes.contains(minute) else { throw CrewError.date }
        guard (-720...840).contains(offset), offset % 15 == 0 else { throw CrewError.offset }
        self.minute = minute
        self.offset = offset
    }

    static func wholeMinute(_ value: Date) throws -> Int {
        let m = floor(value.timeIntervalSince1970 / 60)
        guard m >= Double(minutes.lowerBound), m <= Double(minutes.upperBound) else { throw CrewError.date }
        return Int(m)
    }

    public init(now: Date = .now, in zone: TimeZone = .current) throws {
        let m = try Self.wholeMinute(now)
        let seconds = zone.secondsFromGMT(for: now)
        guard seconds % 60 == 0 else { throw CrewError.offset }
        try self.init(minute: m, offset: seconds / 60)
    }

    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private static func digits(_ text: Substring, _ count: Int) throws -> Int {
        guard text.utf8.count == count, text.utf8.allSatisfy({ (48...57).contains($0) }),
            let value = Int(text)
        else { throw CrewError.date }
        return value
    }

    private static func fixed(_ input: String) throws -> Int {
        let fields = input.dropFirst().split(separator: ":", omittingEmptySubsequences: false)
        guard let sign = input.first, ["+", "-", "−"].contains(sign), fields.count == 2,
            let h = try? digits(fields[0], 2), let m = try? digits(fields[1], 2),
            m < 60, h > 0 || m > 0 || sign == "+"
        else { throw CrewError.offset }
        return (h * 60 + m) * (sign == "+" ? 1 : -1)
    }

    /// Strict civil input. Do not let Calendar normalize an impossible
    /// local date or silently choose the first occurrence of a repeated hour.
    public init(local: String, zone: String) throws {
        let both = local.split(separator: " ", omittingEmptySubsequences: false)
        guard both.count == 2 else { throw CrewError.date }
        let day = both[0].split(separator: "-", omittingEmptySubsequences: false)
        let hour = both[1].split(separator: ":", omittingEmptySubsequences: false)
        guard day.count == 3, hour.count == 2 else { throw CrewError.date }
        let parts = try DateComponents(
            year: Self.digits(day[0], 4), month: Self.digits(day[1], 2),
            day: Self.digits(day[2], 2), hour: Self.digits(hour[0], 2),
            minute: Self.digits(hour[1], 2))
        guard parts.isValidDate(in: Self.utc), let date = Self.utc.date(from: parts),
            let year = parts.year, (1999...2100).contains(year)
        else { throw CrewError.date }
        let civil = Int(date.timeIntervalSince1970 / 60)
        let east: Int
        if ["seattle", "earlier", "later"].contains(zone) {
            guard let pacific = Self.pacific else { throw CrewError.offset }
            // Test the offsets on each side of the reading against the
            // installed zone database instead of assuming US transition dates.
            let nearby: [Int] = [-86_400.0, 86_400.0].map { (seconds: TimeInterval) -> Int in
                pacific.secondsFromGMT(for: date.addingTimeInterval(seconds)) / 60
            }
            let candidates: [Int] = Set(nearby).filter { (candidate: Int) -> Bool in
                let instant = date.addingTimeInterval(TimeInterval(-60 * candidate))
                return pacific.secondsFromGMT(for: instant) == candidate * 60
            }.sorted(by: >)
            guard let first = candidates.first, let last = candidates.last else { throw CrewError.gap }
            if first == last && zone != "seattle" { throw CrewError.single }
            if first != last && zone == "seattle" { throw CrewError.repeated }
            east = zone == "later" ? last : first
        } else {
            east = try Self.fixed(zone)
        }
        try self.init(minute: civil - east, offset: east)
        guard self.local == local else { throw CrewError.date }
    }

    public var local: String {
        let d = Date(timeIntervalSince1970: Double((minute + offset) * 60))
        let c = Self.utc.dateComponents([.year, .month, .day, .hour, .minute], from: d)
        return String(
            format: "%04d-%02d-%02d %02d:%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }
    public var day: String { String(local.prefix(10)) }
    public var time: String { String(local.suffix(5)) }
    public var zoneText: String {
        (offset < 0 ? "-" : "+") + String(format: "%02d:%02d", abs(offset) / 60, abs(offset) % 60)
    }
    public var reading: String { "\(local) UTC\(zoneText)" }

    public func mark(_ activity: CrewStampActivity, source: CrewStampSource, now: Date = .now) throws -> CrewStamp {
        _ = try Self.wholeMinute(now)
        let stamp = CrewStamp(
            minute: minute, offset: offset, activity: activity, source: source,
            enteredAt: Date(timeIntervalSince1970: floor(now.timeIntervalSince1970)))
        try stamp.checkClock()
        return stamp
    }
}

extension CrewStamp {
    public static func capture(_ activity: CrewStampActivity, now: Date = .now, zone: TimeZone = .current) throws
        -> Self
    {
        try CrewMoment(now: now, in: zone).mark(activity, source: .clock, now: now)
    }
    public var moment: CrewMoment? { try? CrewMoment(minute: minute, offset: offset) }
    public var reading: String { moment?.reading ?? "Check clock" }
    public func checkClock() throws {
        let at = try CrewMoment.wholeMinute(enteredAt)
        _ = try CrewMoment(minute: minute, offset: offset)
        guard CrewStampActivity.allKnown.contains(activity), CrewStampSource.allKnown.contains(source),
            source != .clock || at == minute
        else { throw CrewError.clock }
        guard minute <= at else { throw CrewError.future }
    }
}

extension CrewStampActivity {
    public var label: String {
        switch self {
        case .work: "Working"
        case .drive: "Driving"
        case .pause: "Crew break"
        case .wait: "Waiting"
        case .unseen: "Out of sight"
        case .end: "Finished"
        case .unrecognized: "Unknown activity"
        }
    }
    public var action: String {
        switch self {
        case .work: "Work"
        case .drive: "Drive"
        case .pause: "Crew break"
        case .wait: "Wait"
        case .unseen: "I’m away"
        case .end: "Finish"
        case .unrecognized: "Check activity"
        }
    }
}

extension CrewShiftPart {
    public var label: String {
        switch self {
        case .wholeMove: "Whole move"
        case .packing: "Packing"
        case .pickup: "Loading"
        case .delivery: "Unloading"
        case .unpacking: "Unpacking"
        case .unrecognized: "Other work"
        }
    }
}

extension CrewStampSource {
    public var label: String {
        switch self {
        case .clock: "Device clock"
        case .entered: "Entered later"
        case .corrected: "Corrected"
        case .unrecognized: "Unclear"
        }
    }
}

/// New marks are explicit wall readings when typed. Corrections begin
/// with the original offset, even if the household has since traveled.
public struct CrewTimeInput: Sendable {
    public var day: String
    public var time: String
    public var zone: String
    public var fixed: String
    public var activity: CrewStampActivity
    public let previous: CrewStamp?
    public let starting: Bool

    public init(
        correcting: CrewStamp? = nil, near: CrewStamp? = nil, starting: Bool = false,
        now: Date = .now, device: TimeZone = .current
    ) {
        let basis = correcting?.moment ?? near?.moment ?? (try? CrewMoment(now: now, in: device))
        day = basis?.day ?? ""
        time = correcting?.moment?.time ?? ""
        fixed = basis?.zoneText ?? ""
        previous = correcting
        self.starting = starting
        activity = correcting?.activity ?? .work
        if correcting != nil || (near == nil && device.identifier != "America/Los_Angeles") {
            zone = "fixed"
        } else if let basis, let local = try? CrewMoment(local: basis.local, zone: "seattle"), local == basis {
            zone = "seattle"
        } else {
            zone = "fixed"
        }
    }

    public func reading() throws -> CrewMoment {
        try .init(local: day + " " + time, zone: zone == "fixed" ? fixed : zone)
    }

    public func stamp(now: Date = .now) throws -> CrewStamp {
        if starting && activity != .work && activity != .drive { throw CrewError.first }
        return try reading().mark(activity, source: previous == nil ? .entered : .corrected, now: now)
    }
}
