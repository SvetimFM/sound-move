import Foundation
import HomerContracts

extension RateWords {
    /// The format arguments are numeric bands and our own fixed phrases.
    /// No account, move or document text is used here.
    fileprivate func phrase(_ key: Phrase, _ arguments: String...) -> String {
        var result = self(key)
        for (i, value) in arguments.enumerated() {
            result = result.replacingOccurrences(of: "{\(i)}", with: value)
        }
        return result
    }

    public func label(_ basis: MoveCostLineBasis) -> String {
        switch basis.timeUnit {
        case .crewTime: self(.crewTime)
        case .workerTime: self(.workerTime)
        case .day: self(.day)
        case .month: self(.month)
        case .mile: self(.mile)
        case .dailyMiles: self(.dailyMiles)
        case .fuel: self(.fuel)
        case .fixed: self(.fixed)
        default: self(.badChoice)
        }
    }

    public func instructions(_ basis: MoveCostLineBasis) -> String {
        switch basis.timeUnit {
        case .crewTime: self(.crewTimeHint)
        case .workerTime: self(.workerTimeHint)
        case .day: self(.dayHint)
        case .month: self(.monthHint)
        case .mile: self(.mileHint)
        case .dailyMiles: self(.dailyMilesHint)
        case .fuel: self(.fuelHint)
        case .fixed: self(.fixedHint)
        default: self(.badChoice)
        }
    }
    public func recording(_ rule: HourlyRecording) -> String {
        switch rule {
        case .unspecified: self(.unspecified)
        case .nearest: self(.nearest)
        case .minute: self(.minute)
        case .up: self(.up)
        }
    }
    public func help(_ rule: HourlyRecording) -> String {
        switch rule {
        case .unspecified: self(.unspecifiedHint)
        case .nearest: self(.nearestHint)
        case .minute: self(.minuteHint)
        case .up: self(.upHint)
        }
    }
    public func field(_ key: CostField, _ basis: MoveCostLineBasis) -> String {
        let name: Phrase
        switch key {
        case .count:
            name = basis.timeUnit == .workerTime ? .workers : basis == .dailyMiles ? .days : .units
        case .low, .high:
            switch basis.timeUnit {
            case .crewTime, .workerTime: name = .work
            case .day: name = .days
            case .month: name = .months
            default: name = .driven
            }
        case .travelLow, .travelHigh: name = .travel
        case .mpgLow, .mpgHigh: name = .mpg
        case .minimum: name = .minimum
        case .increment: name = .increment
        case .allowance: name = basis == .dailyMiles ? .perDay : .allowance
        }
        return self(name) + (key.optional ? " · " + self(.high) : "")
    }

    public func issue(_ error: Error, input: CostLineInput) -> String {
        if let issue = error as? BudgetError {
            return self(issue == .reversed ? .badHigh : .badLow)
        }
        if let issue = error as? MoveInputError {
            if issue == .price { return self(.badMoney) }
            if issue == .required {
                for key in input.fields where !key.optional {
                    if (input.values[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return phrase(.needInteger, field(key, input.basis).lowercased())
                    }
                }
                return self(.blankMinutes)
            }
        }
        guard let issue = error as? CostError else { return self(.badAll) }
        switch issue {
        case .amount: return self(.badRate)
        case .whole: return self(.badWhole)
        case .time: return self(.badTime)
        case .recording:
            if input.recording == .up, let increment = input.values[.increment],
                Int(increment.trimmingCharacters(in: .whitespacesAndNewlines)) == 1
            {
                return self(.badSingle)
            }
            return self(.badRecording)
        case .zeroTime: return self(.badZero)
        case .minimum:
            return input.recording == .nearest ? self(.badMinimum) : self(.badMinimum) + " " + self(.badIncrement)
        case .count: return self(.badWorkers)
        case .period: return self(.badPeriod)
        case .mileage: return self(.badMileage)
        case .fuel: return self(.badFuel)
        case .fields: return self(.badFields)
        case .limit: return self(.badLimit)
        default: return self(.badAll)
        }
    }
}

/// These values were checked in CostCalculation. Translate the explanation
/// without charging again or recomputing the allowance or rounded time.
enum CostFormula: Sendable {
    case single
    case hourly(work: String, travel: String, shift: HourlyShift, workers: Int?)
    case period(days: Bool, single: Bool, billed: String, count: Int)
    case mileage(driven: String, included: Int, days: Int?, excess: String)
    case fuel(miles: String, mpg: String)

    func description(rate: String, _ text: RateWords) -> String {
        switch self {
        case .single:
            return text.phrase(.fixedMethod, rate)
        case .hourly(let work, let travel, let shift, let workers):
            let how: String
            switch shift.recording {
            case .nearest: how = text(.roundedNearest)
            case .up: how = text.phrase(.roundedUp, String(shift.increment))
            case .minute: how = text(.recordMinute)
            case .unspecified: return text(.badRecording)
            }
            let who: String
            if let workers {
                who = workers == 1 ? text(.oneWorker) : text.phrase(.manyWorkers, String(workers))
            } else {
                who = text(.crewPrice)
            }
            func band(_ range: ClosedRange<Int>) -> String {
                range.lowerBound == range.upperBound ? "\(range.lowerBound)" : "\(range.lowerBound)–\(range.upperBound)"
            }
            return text.phrase(
                .timeMethod, work, travel, band(shift.recorded), how, String(shift.minimum), rate, who,
                band(shift.billed))
        case .period(let days, let single, let billed, let count):
            let periods: RateWords.Phrase = days ? (single ? .oneDay : .manyDays) : (single ? .oneMonth : .manyMonths)
            return text.phrase(
                .perPeriod, rate, text(days ? .aDay : .aMonth), billed, text(periods), String(count),
                text(count == 1 ? .oneUnit : .manyUnits))
        case .mileage(let driven, let included, let days, let excess):
            let allowance: String
            if let days {
                allowance =
                    days == 1
                    ? text.phrase(.onePooled, String(included)) : text.phrase(.pooled, String(included), String(days))
            } else {
                allowance = text.phrase(.included, String(included))
            }
            return text.phrase(.mileMethod, driven, allowance, rate, excess)
        case .fuel(let miles, let mpg):
            return text.phrase(.fuelMethod, miles, mpg, rate)
        }
    }
}
