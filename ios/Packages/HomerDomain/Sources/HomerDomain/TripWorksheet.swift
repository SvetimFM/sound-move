import Foundation

/// A one-vehicle planning exercise. Only in memory. No live location,
/// billed mileage, cost worksheet, booking, authority or price is implied.
public enum TripProblem: String, Error, LocalizedError, Equatable, Sendable {
    case loads, distance, time, available, backwards, returnMissing, noOutward, tooFar, noRoad

    public var errorDescription: String? { message(TripWords()) }
    public func message(_ text: TripWords) -> String {
        switch self {
        case .loads: text(.badLoads)
        case .distance: text(.badDistance)
        case .time: text(.badTime)
        case .available: text(.badAvailable)
        case .backwards: text(.badBackwards)
        case .returnMissing: text(.badReturnMissing)
        case .noOutward: text(.badNoOutward)
        case .tooFar: text(.badTooFar)
        case .noRoad: text(.badNoRoad)
        }
    }
}

public struct TripBand: Equatable, Sendable {
    public let low: Int
    public let high: Int
    init(_ low: Int, _ high: Int) {
        self.low = low
        self.high = high
    }
    func times(_ count: Int) -> Self { Self(low * count, high * count) }
    func plus(_ other: Self?) -> Self { Self(low + (other?.low ?? 0), high + (other?.high ?? 0)) }
    public var text: String { low == high ? "\(low)" : "\(low)–\(high)" }
    public var duration: String { duration(TripWords()) }
    public func duration(_ t: TripWords) -> String {
        let hour = t.spanish ? "h" : "hr"
        func label(_ n: Int) -> String {
            if n < 60 { return "\(n) min" }
            return n % 60 == 0 ? "\(n/60) \(hour)" : "\(n/60) \(hour) \(n%60) min"
        }
        return low == high ? label(low) : label(low) + "–" + label(high)
    }
}

/// Round the bounds out across the actual routes returned. These are car
/// figures from one request, never a traffic envelope or a truck clearance.
public struct CarRoutes: Sendable, Equatable {
    public let miles: TripBand
    public let minutes: TripBand
    public let count: Int
    public let hasTolls: Bool
    public init(_ choices: [(meters: Double, seconds: Double, tolls: Bool)]) throws {
        guard let first = choices.first else { throw TripProblem.noRoad }
        var lowM = first.meters
        var highM = lowM
        var lowT = first.seconds
        var highT = lowT
        for route in choices {
            guard
                route.meters.isFinite && route.seconds.isFinite && route.meters > 0 && route.seconds > 0
                    && route.meters <= 16_093_440 && route.seconds <= 2_592_000
            else { throw TripProblem.noRoad }
            lowM = min(lowM, route.meters)
            highM = max(highM, route.meters)
            lowT = min(lowT, route.seconds)
            highT = max(highT, route.seconds)
        }
        miles = TripBand(Int(floor(lowM / 1609.344)), Int(ceil(highM / 1609.344)))
        minutes = TripBand(Int(floor(lowT / 60)), Int(ceil(highT / 60)))
        count = choices.count
        hasTolls = choices.contains { $0.tolls }
    }
    public var basis: String { basis(TripWords()) }
    public func basis(_ t: TripWords) -> String {
        let paths = count == 1 ? t(.oneCar) : "\(count) \(t(.manyCars))"
        return paths + " " + t(.mapBasis)
    }
}

public struct TripWorksheet: Equatable, Sendable {
    public struct Pair: Equatable, Sendable {
        public var low: String
        public var high: String
        public init(_ low: String = "", _ high: String = "") {
            self.low = low
            self.high = high
        }
        func parse(_ problem: TripProblem, bounds: ClosedRange<Int>) throws -> TripBand? {
            guard let lo = try TripWorksheet.whole(low, bounds, problem) else {
                if !high.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw TripProblem.backwards }
                return nil
            }
            let hi = try TripWorksheet.whole(high, bounds, problem) ?? lo
            guard hi >= lo else { throw TripProblem.backwards }
            return .init(lo, hi)
        }
    }

    public var loads = "1"
    public var returnAfter = false
    public var differentReturn = false
    public var miles = Pair()
    public var minutes = Pair()
    public var backMiles = Pair()
    public var backMinutes = Pair()
    public var handling = Pair()
    public var extraMiles = Pair()
    public var extraMinutes = Pair()
    public var available = ""

    public init() {}
    public var showsReturn: Bool {
        returnAfter || ((try? Self.whole(loads, 1...20, .loads)) ?? 1) > 1
    }

    private static func whole(_ source: String, _ range: ClosedRange<Int>, _ problem: TripProblem) throws -> Int? {
        let value = source.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return nil }
        guard value.utf8.count <= 6, value.utf8.allSatisfy({ (48...57).contains($0) }),
            let n = Int(value), range.contains(n)
        else { throw problem }
        return n
    }

    /// A car preview can only be supplied for this temporary calculation.
    /// Manual fields are left intact when changing the source.
    public func calculate(using car: CarRoutes? = nil) throws -> TripReview {
        guard let loads = try Self.whole(loads, 1...20, .loads) else { throw TripProblem.loads }
        let back = loads - 1 + (returnAfter ? 1 : 0)
        let separate = differentReturn && back > 0
        let forwardMiles = try car?.miles ?? miles.parse(.distance, bounds: 0...10_000)
        let forwardTime = try car?.minutes ?? minutes.parse(.time, bounds: 1...43_200)
        guard forwardTime != nil || forwardMiles != nil else { throw TripProblem.noOutward }
        let returnMiles = try separate ? backMiles.parse(.distance, bounds: 0...10_000) : forwardMiles
        let returnTime = try separate ? backMinutes.parse(.time, bounds: 1...43_200) : forwardTime
        guard (returnTime == nil) == (forwardTime == nil), (returnMiles == nil) == (forwardMiles == nil) else {
            throw TripProblem.returnMissing
        }
        let extra = try extraMinutes.parse(.time, bounds: 0...43_200)
        let other = try extraMiles.parse(.distance, bounds: 0...10_000)
        if other != nil && forwardMiles == nil { throw TripProblem.noOutward }
        let labor = try handling.parse(.time, bounds: 0...43_200)
        let limit = try Self.whole(available, 1...43_200, .available)
        let driving = forwardTime?.times(loads).plus(returnTime?.times(back))
        let totalMiles = forwardMiles?.times(loads).plus(returnMiles?.times(back)).plus(other)
        if let totalMiles, totalMiles.high > 100_000 { throw TripProblem.tooFar }
        // Count known loading and incidental work even when the drive
        // time is missing. An unknown drive alone never reads as zero.
        let handling = labor?.times(loads)
        let known = (driving ?? TripBand(0, 0)).plus(handling).plus(extra)
        let time = driving != nil || known.high > 0 ? known : nil
        var missing = [TripWords.Phrase]()
        if forwardTime == nil { missing.append(.openDriving) }
        if labor == nil { missing.append(.openHandling) }
        if extra == nil { missing.append(.openExtras) }
        let status: TripReview.Status
        if let limit, let time, time.low > limit {
            status = .over
        } else if !missing.isEmpty {
            status = .incomplete
        } else if let limit, let time {
            status = time.high > limit ? .tight : .within
        } else {
            status = .noLimit
        }
        return TripReview(
            loads: loads, returns: back, sameReturn: back > 0 && !separate,
            mileage: totalMiles, extraMilesOpen: other == nil, driving: driving,
            handling: handling, extra: extra, elapsed: time, missingFields: missing, available: limit, status: status,
            car: car)
    }
}

public struct TripReview: Equatable, Sendable {
    public enum Status: String, Equatable, Sendable {
        case over, tight, within, incomplete, noLimit
        public var message: String { message(TripWords()) }
        public func message(_ text: TripWords) -> String {
            switch self {
            case .over: text(.over)
            case .tight: text(.tight)
            case .within: text(.within)
            case .incomplete: text(.incomplete)
            case .noLimit: text(.noLimit)
            }
        }
    }

    public let loads: Int
    public let returns: Int
    public let sameReturn: Bool
    public let mileage: TripBand?
    public let extraMilesOpen: Bool
    public let driving: TripBand?
    public let handling: TripBand?
    public let extra: TripBand?
    public let elapsed: TripBand?
    let missingFields: [TripWords.Phrase]
    public var hasCompleteTime: Bool { missingFields.isEmpty }
    public var missing: [String] { missingFields.map { TripWords()($0) } }
    public let available: Int?
    public let status: Status
    public let car: CarRoutes?

    /// Only a complete range has a usable upper bound. For partial
    /// entries that already run over, say how many minutes at least.
    public func margin(_ text: TripWords = TripWords()) -> String? {
        guard let elapsed, let available else { return nil }
        let lo = available - elapsed.high
        let hi = available - elapsed.low
        if !hasCompleteTime {
            return hi < 0 ? "\(text(.shortAtLeast)) \(-hi) min." : nil
        }
        if hi < 0 { return "\(text(.short)) · \(TripBand(-hi, -lo).text) min." }
        if lo > 0 { return "\(text(.spare)) · \(TripBand(lo, hi).text) min." }
        if lo == 0 && hi == 0 { return text(.exact) }
        func edge(_ n: Int) -> String {
            n == 0 ? text(.noMargin) : "\(abs(n)) \(text(n > 0 ? .minutesToSpare : .minutesOver))"
        }
        return "\(text(.fast)) · \(edge(hi)). \(text(.slow)) · \(edge(lo))."
    }
    public var detail: String { detail(TripWords()) }
    public func detail(_ text: TripWords) -> String {
        "\(loads) \(text(loads == 1 ? .trip : .trips)) · \(returns) \(text(returns == 1 ? .singleBack : .manyBack))"
    }

    public var explanation: String { explanation(TripWords()) }
    public func explanation(_ text: TripWords) -> String {
        var parts = [String]()
        if sameReturn { parts.append(text(.sameReturn)) }
        if !hasCompleteTime {
            parts.append(text(.openTime) + " · " + missingFields.map { text($0) }.joined(separator: ", ") + ".")
        }
        if mileage == nil {
            parts.append(text(.openMileage))
        } else if extraMilesOpen {
            parts.append(text(.openExtraMiles))
        }
        return parts.joined(separator: " ")
    }
    public var basis: String { TripWords()(.basis) }
}
