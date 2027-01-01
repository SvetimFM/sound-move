import Foundation
import HomerContracts

public enum CostError: LocalizedError, Sendable, Equatable {
    case amount, whole, time, recording, zeroTime, minimum, count, period, mileage, fuel, fields, limit
    case name, current, changed, earlier, duplicated, coverage, selection

    public var errorDescription: String? {
        switch self {
        case .amount: "Enter the written rate in USD. A high rate must be at least the low rate."
        case .whole: "Use whole numbers for counts, minutes, miles and fuel economy."
        case .time: "Enter 1–10,080 work minutes and 0–10,080 additional travel minutes. Check both ranges."
        case .recording: "Choose how the company records time and check the increment."
        case .zeroTime: "This rounds to zero minutes. Check the minimum or ask how short jobs are billed."
        case .minimum: "Enter a minimum of 0–10,080 minutes and an increment of 1–1,440 minutes. Use a minimum that is a multiple of the increment."
        case .count: "Enter 1–100 workers or units."
        case .period: "Enter 1–366 billed days or 1–120 billed months. Check the range."
        case .mileage: "Enter the total miles driven and included miles from 0 to 100,000. Check the range and any number of billed days."
        case .fuel: "Enter 1–150 miles per US gallon. Check the range."
        case .fields: "Review the calculation. Some inputs are missing or belong to another billing method."
        case .limit: "Check the units. Keep each option at or below $9,999,999.99 with at most 30 added rates and 30 reservations."
        case .name: "Give the option a short name of up to 60 characters. Leave out addresses, phone numbers and codes."
        case .current: "The move or option changed. Reopen it and check the latest versions."
        case .changed: "The inputs changed. Check the dates, contents and prices again before saving."
        case .earlier: "A price is missing or has a later version. Review the sources and explicitly select the current ones."
        case .duplicated: "Choose just one version of a booking. Remove any repeated selection."
        case .coverage: "Review each cost area before confirming the comparison."
        case .selection: "Choose two different current options for this move."
        }
    }
}

/// A fractional number of cents. Inputs are bounded before multiplication
/// (the largest numerator is 100,000 miles × 999,999,999 cents per mile).
private struct ChargePart: Sendable {
    let amount: Int
    let divisor: Int

    init(_ amount: Int, _ divisor: Int = 1) {
        self.amount = amount
        self.divisor = divisor
    }
}

/// Keep partial cents until the end, including mixed fuel efficiencies. A
/// sum of up to 30 fractions with denominators of 1…150 can exceed UInt64
/// in the denominator. Only small whole multipliers and addition are needed.
private struct FractionSum {
    private var whole = 0
    private var numerator = [0]
    private var denominator = [1]
    private static let base = 1_000_000

    mutating func add(_ charge: ChargePart) {
        whole += charge.amount / charge.divisor
        let rest = charge.amount % charge.divisor
        guard rest > 0 else { return }
        // n/d + r/q = (nq + dr) / dq. Both inputs are below one.
        var n = 0, d = 0
        for i in denominator.indices {
            n += numerator[i] * charge.divisor + denominator[i] * rest
            d += denominator[i] * charge.divisor
            numerator[i] = n % Self.base
            denominator[i] = d % Self.base
            n /= Self.base
            d /= Self.base
        }
        if n != 0 || d != 0 {
            numerator.append(n)
            denominator.append(d)
        }
        if !numerator.reversed().lexicographicallyPrecedes(denominator.reversed()) {
            whole += 1
            var borrow = 0
            for i in denominator.indices {
                let digit = numerator[i] - denominator[i] - borrow
                borrow = digit < 0 ? 1 : 0
                numerator[i] = digit + borrow * Self.base
            }
        }
    }

    var floor: Int { whole }
    var ceiling: Int { whole + (numerator.contains(where: { $0 != 0 }) ? 1 : 0) }
}

public struct CostCalculation: Sendable {
    public let line: MoveCostLine
    public let shift: HourlyShift?
    private let formula: CostFormula
    public var method: String { method(RateWords()) }
    public func method(_ text: RateWords) -> String {
        let rate = TransportBudget.Comparison.display(line.rateLow.amountCents...line.rateHigh.amountCents)
        return formula.description(rate: rate, text)
    }
    public let cents: ClosedRange<Int>
    public var display: String { TransportBudget.Comparison.display(cents) }
    public var heading: String { line.category.label + " · " + line.part.label }
    private let lower: ChargePart
    private let upper: ChargePart

    public init(_ line: MoveCostLine) throws {
        self.line = line
        let a = line.rateLow.amountCents, b = line.rateHigh.amountCents
        guard MoveMoney.isValid(line.rateLow), MoveMoney.isValid(line.rateHigh), a <= b else { throw CostError.amount }
        let time = line.basis.isTime
        let count = [.workerTime, .workerQuarter, .day, .month, .dailyMiles].contains(line.basis)
        let miles = line.basis == .mile || line.basis == .dailyMiles
        let fuel = line.basis == .fuel
        guard MoveCostCategory.allKnown.contains(line.category), MoveCostLinePart.allKnown.contains(line.part),
              (line.count != nil) == count,
              (line.low != nil) == (line.basis != .fixed), (line.high != nil) == (line.basis != .fixed),
              [line.travelLow, line.travelHigh, line.minimum, line.increment].allSatisfy({ ($0 != nil) == time }),
              (line.allowance != nil) == miles,
              (line.mpgLow != nil) == fuel, (line.mpgHigh != nil) == fuel
        else { throw CostError.fields }
        shift = time ? try HourlyShift(line) : nil
        let units = line.count ?? 1
        if count && line.basis != .dailyMiles && !(1...100).contains(units) { throw CostError.count }
        let q = line.low ?? 1, r = line.high ?? 1
        func band(_ x: Int, _ y: Int) -> String { x == y ? "\(x)" : "\(x)–\(y)" }
        switch line.basis {
        case .fixed:
            lower = .init(a)
            upper = .init(b)
            formula = .single
        case .crewTime, .workerTime, .crewQuarter, .workerQuarter:
            guard let shift, let start = line.travelLow, let end = line.travelHigh else { throw CostError.fields }
            let x = shift.billed.lowerBound, y = shift.billed.upperBound
            lower = .init(a * units * x, 60)
            upper = .init(b * units * y, 60)
            formula = .hourly(work: band(q,r), travel: band(start,end), shift: shift, workers: line.count)
        case .day, .month:
            let days = line.basis == .day
            guard q >= 1, q <= r, r <= (days ? 366 : 120) else { throw CostError.period }
            lower = .init(a * units * q)
            upper = .init(b * units * r)
            formula = .period(days: days, single: r == 1, billed: band(q, r), count: units)
        case .mile, .dailyMiles:
            guard let included = line.allowance, (0...100_000).contains(included), (1...366).contains(units),
                  q >= 0, q <= r, r <= 100_000 else { throw CostError.mileage }
            let x = max(0, q - included * units), y = max(0, r - included * units)
            lower = .init(a * x)
            upper = .init(b * y)
            formula = .mileage(driven: band(q,r), included: included, days: line.count, excess: band(x,y))
        case .fuel:
            guard q >= 0, q <= r, r <= 100_000 else { throw CostError.mileage }
            guard let slow = line.mpgLow, let fast = line.mpgHigh, slow >= 1, slow <= fast, fast <= 150
            else { throw CostError.fuel }
            lower = .init(a * q, fast)
            upper = .init(b * r, slow)
            formula = .fuel(miles: band(q,r), mpg: band(slow,fast))
        default: throw CostError.fields
        }
        cents = try Self.total([lower], [upper])
    }

    public static func total(_ calculations: [Self]) throws -> ClosedRange<Int> {
        guard calculations.count <= 30 else { throw CostError.limit }
        return try total(calculations.map(\.lower), calculations.map(\.upper))
    }

    private static func total(_ lows: [ChargePart], _ highs: [ChargePart]) throws -> ClosedRange<Int> {
        var lower = FractionSum(), upper = FractionSum()
        lows.forEach { lower.add($0) }
        highs.forEach { upper.add($0) }
        guard upper.ceiling <= MoveMoney.upperBound else { throw CostError.limit }
        return lower.floor...upper.ceiling
    }

    public static let explanation = "Planning range in USD from your inputs. The low end combines lower costs and the high end combines higher costs. Totals keep partial cents until the end, rounding down at the low end and up at the high end. Actual billing and rounding can differ."
}
