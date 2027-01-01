import Foundation
import HomerContracts

/// How a written hourly rate treats one shift. Selecting a route alone
/// cannot pick a rule or minimum for the resident.
public enum HourlyRecording: String, CaseIterable, Sendable {
    case unspecified, nearest, minute, up

    public var label: String {
        switch self {
        case .unspecified: "Choose the written rule"
        case .nearest: "Nearest 15 minutes"
        case .minute: "By the minute"
        case .up: "Round up to an increment"
        }
    }

    public var note: String {
        switch self {
        case .unspecified: "Check whether the company records exact minutes or rounds the total."
        case .nearest:
            "Add work and extra travel once. For example, 67 minutes becomes 60 and 68 becomes 75. Then apply the stated minimum."
        case .minute: "Use the work and extra travel minutes together. Apply the minimum once."
        case .up: "Only use this if the terms explicitly round up. At a 15-minute increment, 61 minutes becomes 75."
        }
    }

    public static func rule(_ line: MoveCostLine) -> Self {
        switch line.basis {
        case .crewQuarter, .workerQuarter: .nearest
        case .crewTime, .workerTime: line.increment == 1 ? .minute : .up
        default: .unspecified
        }
    }
}

extension MoveCostLineBasis {
    public var timeUnit: MoveCostLineBasis {
        switch self {
        case .crewQuarter: .crewTime
        case .workerQuarter: .workerTime
        default: self
        }
    }

    public var isTime: Bool { timeUnit == .crewTime || timeUnit == .workerTime }
    public static var billingUnits: [Self] { allKnown.filter { $0.timeUnit == $0 } }
}

/// Minute rounding and money rounding happen in different places. The
/// nearest-quarter midpoint lies between two whole minutes, so no tie rule
/// is needed. Use the same written minimum for both endpoints.
public struct HourlyShift: Equatable, Sendable {
    public let recording: HourlyRecording
    public let total: ClosedRange<Int>
    public let recorded: ClosedRange<Int>
    public let billed: ClosedRange<Int>
    public let minimum: Int
    public let increment: Int

    public init(_ line: MoveCostLine) throws {
        let rule = HourlyRecording.rule(line)
        guard rule != .unspecified,
            let low = line.low, let high = line.high,
            let start = line.travelLow, let end = line.travelHigh,
            low > 0, low <= high, high <= 10_080, start >= 0, start <= end, end <= 10_080
        else { throw CostError.time }
        guard let step = line.increment, let floor = line.minimum,
            (0...10_080).contains(floor)
        else { throw CostError.minimum }
        try self.init(rule: rule, work: low...high, extra: start...end, minimum: floor, increment: step)
    }

    /// The crew log can compare time even without a price on the invoice.
    init(
        rule: HourlyRecording, work: ClosedRange<Int>, extra: ClosedRange<Int>, minimum floor: Int, increment step: Int
    ) throws {
        guard rule != .unspecified, work.lowerBound > 0, work.upperBound <= 10_080,
            extra.lowerBound >= 0, extra.upperBound <= 10_080, (0...10_080).contains(floor)
        else {
            throw CostError.time
        }
        let low = work.lowerBound
        let high = work.upperBound
        let start = extra.lowerBound
        let end = extra.upperBound
        if rule == .nearest {
            guard step == 15 else { throw CostError.recording }
        } else {
            guard (1...1_440).contains(step), floor % step == 0,
                (rule == .minute) == (step == 1)
            else { throw CostError.minimum }
        }
        func minutes(_ n: Int) -> Int {
            let bias = rule == .nearest ? 7 : step - 1
            return ((n + bias) / step) * step
        }
        recording = rule
        increment = step
        minimum = floor
        total = (low + start)...(high + end)
        recorded = minutes(total.lowerBound)...minutes(total.upperBound)
        billed = max(minimum, recorded.lowerBound)...max(minimum, recorded.upperBound)
        guard billed.lowerBound > 0 else { throw CostError.zeroTime }
    }

    public var method: String {
        let range =
            recorded.lowerBound == recorded.upperBound
            ? "\(recorded.lowerBound)" : "\(recorded.lowerBound)–\(recorded.upperBound)"
        let basis =
            switch recording {
            case .nearest: "rounded to the nearest 15 minutes"
            case .minute: "by the minute"
            case .up: "rounded up in \(increment)-minute increments"
            case .unspecified: "check the written terms"
            }
        return "\(range) min \(basis). Minimum \(minimum) min."
    }
}
