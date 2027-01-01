import Foundation
import HomerContracts

public enum CrewChange: Sendable {
    case mark(CrewStamp)
    case correct(CrewStamp, with: CrewStamp)
    case remove(CrewStamp)
    case join(CrewStamp, restart: CrewStamp)
    case details(CrewShiftPart, offer: UUID?, terms: CrewBill)
}

extension CrewShift {
    public static func start(_ mark: CrewStamp, part: CrewShiftPart = .wholeMove) throws -> Self {
        guard mark.source != .corrected else { throw CrewError.prior }
        let new = Self(part: part, offerId: nil, marks: [mark], retired: [], bill: .blank)
        try new.checkLog()
        return new
    }

    public var finished: Bool { marks.last?.activity == .end }

    public func checkLog() throws {
        guard CrewShiftPart.allKnown.contains(part) else { throw CrewError.incomplete }
        guard let first = marks.first, first.activity == .work || first.activity == .drive else {
            throw CrewError.first
        }
        guard marks.count <= 64, retired.count <= 64, finished || marks.count < 64 else { throw CrewError.marks }
        for mark in marks + retired { try mark.checkClock() }
        guard marks.filter({ $0.source == .corrected }).count <= retired.count else { throw CrewError.prior }
        for (a, b) in zip(marks, marks.dropFirst()) {
            guard a.minute != b.minute else { throw CrewError.sameTime }
            guard a.minute < b.minute else { throw CrewError.order }
            guard a.activity != .end else { throw CrewError.ended }
            guard a.activity != b.activity else { throw CrewError.sameActivity }
            guard b.minute - first.minute <= 1440,
                b.activity == .end || b.minute - first.minute < 1440
            else { throw CrewError.long }
        }
        try bill.checkTerms()
    }

    /// Work → break → work needs an explicit decision about both readings.
    /// An ordinary deletion must not silently discard the second work mark.
    public func restartAfterExcluding(_ old: CrewStamp) -> CrewStamp? {
        guard let i = marks.firstIndex(of: old), i > 0, i + 1 < marks.count,
            marks[i - 1].activity == marks[i + 1].activity
        else { return nil }
        return marks[i + 1]
    }

    public func applying(_ change: CrewChange) throws -> Self {
        try checkLog()
        var current = marks
        var earlier = retired
        var stage = part
        var link = offerId
        var terms = bill
        switch change {
        case .mark(let mark):
            guard mark.source != .corrected else { throw CrewError.prior }
            if mark.source == .clock, let last = current.last, last.minute > mark.minute { throw CrewError.order }
            let index = current.firstIndex { $0.minute >= mark.minute } ?? current.count
            guard index == current.count || current[index].minute != mark.minute else { throw CrewError.sameTime }
            current.insert(mark, at: index)
        case .correct(let old, let replacement):
            guard let index = current.firstIndex(of: old) else { throw CrewError.stale }
            guard replacement.source == .corrected else { throw CrewError.prior }
            guard
                old.minute != replacement.minute || old.offset != replacement.offset
                    || old.activity != replacement.activity
            else { throw CrewError.noChange }
            current[index] = replacement
            earlier.append(old)
        case .remove(let old):
            guard let index = current.firstIndex(of: old) else { throw CrewError.stale }
            earlier.append(current.remove(at: index))
        case .join(let old, let restart):
            guard let index = current.firstIndex(of: old), restartAfterExcluding(old) == restart else {
                throw CrewError.stale
            }
            earlier += [old, restart]
            current.removeSubrange(index...index + 1)
        case .details(let value, let id, let updated):
            stage = value
            link = id
            terms = updated
        }
        let new = Self(part: stage, offerId: link, marks: current, retired: earlier, bill: terms)
        try new.checkLog()
        return new
    }
}

/// Duration of each *closed* interval. Looking at the current time on
/// a different device cannot change the history or an invoice result.
public struct CrewTime: Equatable, Sendable {
    public let work: Int
    public let drive: Int
    public let pause: Int
    public let wait: Int
    public let unseen: Int
    public var elapsed: Int { work + drive + pause + wait + unseen }

    init(_ log: CrewShift) {
        var minutes = [CrewStampActivity: Int]()
        for (a, b) in zip(log.marks, log.marks.dropFirst()) {
            minutes[a.activity, default: 0] += b.minute - a.minute
        }
        work = minutes[.work, default: 0]
        drive = minutes[.drive, default: 0]
        pause = minutes[.pause, default: 0]
        wait = minutes[.wait, default: 0]
        unseen = minutes[.unseen, default: 0]
    }
}

public struct CrewDifference: Equatable, Sendable {
    public enum Direction: String, Sendable { case above, within, below }
    public let direction: Direction
    public let delta: ClosedRange<Int>

    init?(_ figure: Int?, _ range: ClosedRange<Int>?) {
        guard let figure, let range else { return nil }
        if figure < range.lowerBound {
            direction = .below
            delta = (range.lowerBound - figure)...(range.upperBound - figure)
        } else if figure > range.upperBound {
            direction = .above
            delta = (figure - range.upperBound)...(figure - range.lowerBound)
        } else {
            direction = .within
            delta = 0...0
        }
    }

    public func label(money: Bool) -> String {
        guard direction != .within else { return "Within this comparison" }
        let value = money ? TransportBudget.Comparison.display(delta) : CrewReview.band(delta) + " min"
        return "\(value) \(direction.rawValue) this comparison"
    }
}

public struct CrewReview: Sendable {
    public let log: CrewShift
    public let observed: CrewTime
    public let counted: ClosedRange<Int>
    public let time: HourlyShift?
    public let price: CostCalculation?
    public let questions: [String]
    public var timeDifference: CrewDifference? { CrewDifference(log.bill.chargedMinutes, time?.billed) }
    public var priceDifference: CrewDifference? { CrewDifference(log.bill.chargedAmount?.amountCents, price?.cents) }

    public init(_ log: CrewShift) throws {
        try log.checkLog()
        self.log = log
        let seen = CrewTime(log)
        let b = log.bill
        observed = seen
        let lower = seen.work + (b.drive == .include ? seen.drive : 0) + (b.wait == .include ? seen.wait : 0)
        let upper = seen.work + (b.drive != .exclude ? seen.drive : 0) + (b.wait != .exclude ? seen.wait : 0)
        counted = lower...upper
        var ask = [String]()
        if !log.finished {
            ask.append("Finish this log before comparing the bill. The current interval is still open.")
        }
        if seen.unseen > 0 {
            ask.append("You missed \(seen.unseen) min. Ask for the time entries before comparing this shift.")
        }
        if seen.work == 0 && log.finished {
            ask.append("No work interval here. Check how the trip was priced separately.")
        }
        let complete = ask.isEmpty
        if seen.drive > 0 && b.drive == .unknown { ask.append("Does the rate include the \(seen.drive) min drive?") }
        if seen.wait > 0 && b.wait == .unknown { ask.append("How did the company count the \(seen.wait) min wait?") }
        if b.outside == nil { ask.append("Check travel outside this log. Enter 0 for none.") }
        if b.recording == .unknown { ask.append("How does the company record time?") }
        if b.recording == .up && b.increment == nil { ask.append("Check the round-up increment.") }
        if b.minimum == nil { ask.append("What minimum applies? Enter 0 for none.") }
        var clock: HourlyShift?
        var money: CostCalculation?
        if complete, let floor = b.minimum, let step = b.step, let extra = b.outside {
            do {
                clock = try HourlyShift(
                    rule: b.recording.rule, work: counted, extra: extra...extra,
                    minimum: floor, increment: step)
            } catch CostError.zeroTime { ask.append(CostError.zeroTime.localizedDescription) }
            if clock != nil {
                if b.basis == .unknown { ask.append("Is the rate per worker or for the whole crew?") }
                if b.varies {
                    ask.append("The crew size changed. Ask for separate hours per person before comparing the amount.")
                } else if b.basis == .worker && b.workers == nil {
                    ask.append("How many workers were at this rate for the full shift?")
                }
                if b.rate == nil { ask.append("Check the written hourly rate for a dollar comparison.") }
                if let rate = b.rate, b.basis == .crew || b.workers != nil {
                    let prefix = b.basis == .worker ? "worker" : "crew"
                    let basis = MoveCostLineBasis(rawValue: prefix + (b.recording == .nearest ? "_quarter" : "_time"))
                    let line = MoveCostLine(
                        category: .labor, part: .init(rawValue: log.part.rawValue), basis: basis,
                        rateLow: rate, rateHigh: rate, count: b.workers, low: lower, high: upper,
                        travelLow: extra, travelHigh: extra, minimum: floor, increment: step,
                        allowance: nil, mpgLow: nil, mpgHigh: nil)
                    do { money = try CostCalculation(line) } catch CostError.limit {
                        ask.append("That amount exceeds $9,999,999.99. Check the time and rate.")
                    }
                }
            }
        }
        time = clock
        price = money
        questions = ask
    }

    public static func band(_ range: ClosedRange<Int>) -> String {
        range.lowerBound == range.upperBound ? "\(range.lowerBound)" : "\(range.lowerBound)–\(range.upperBound)"
    }
}
