import Foundation
import HomerContracts

public extension MoveCostCategory {
    var label: String {
        switch self {
        case .transport: "Transport and equipment"
        case .labor: "Packing, loading and unloading"
        case .travel: "Travel, miles, fuel and tolls"
        case .supplies: "Cartons, supplies and tools"
        case .storage: "Storage and deliveries"
        case .access: "Permits, stairs and access"
        case .protection: "Protection fees"
        default: "Taxes, fees and other costs"
        }
    }
}

public extension MoveCostSheetMethod {
    var label: String { MovePlanSelectedMethod(rawValue: rawValue).label }
    var tradeoff: String {
        switch self {
        case .professional: "Confirm the carrier, crew, arrival windows, packing and who handles stairs and setup."
        case .container: "Check space and permits for placement, pickup and delivery dates, storage periods and help at both ends."
        case .rental: "Allow time for pickup, loading, driving, unloading, refueling and return. Check vehicle size and payload."
        default: "Check the number of trips, who can help, what fits and how you’ll handle any change of plans."
        }
    }
}

public extension MoveCostLinePart {
    var label: String {
        switch self {
        case .wholeMove: "Whole move"
        case .pickup: "Loading"
        case .trip: "In transit"
        case .delivery: "Unloading"
        default: rawValue.capitalized
        }
    }
}

public extension MoveCostLineBasis {
    var label: String {
        switch self {
        case .fixed: "Single price"
        case .crewTime: "Hour for the whole crew"
        case .crewQuarter: "Hour for the crew · nearest 15 minutes"
        case .workerQuarter: "Hour per worker · nearest 15 minutes"
        case .workerTime: "Hour per worker"
        case .day: "Day per unit"
        case .month: "Month per unit"
        case .mile: "Trip · extra mile"
        case .dailyMiles: "Pooled days · extra mile"
        case .fuel: "Fuel per US gallon"
        default: "Unknown basis"
        }
    }

    var explanation: String {
        switch self {
        case .crewTime, .workerTime, .crewQuarter, .workerQuarter:
            "Use one line per shift. Enter 0 for included travel or no minimum. Count travel only once. Check if travel has a different rate."
        case .day, .month:
            "Count the billed periods on the agreement, including any rounding. Use separate lines for different rates."
        case .mile:
            "Include all miles you expect to drive, including the return. Enter 0 if there are no included miles."
        case .dailyMiles:
            "Use this only if the company pools miles across days. For a limit that resets each day, add one trip allowance line per day."
        case .fuel:
            "Use actual driving miles, including return trips. Include miles covered by the rental. Enter expected miles per gallon loaded, using whole numbers."
        default:
            "Count a price once. Leave out deposits credited to a total and costs already in a booking, offer or line."
        }
    }
}

public enum CostField: Sendable, Hashable {
    case count, low, high, travelLow, travelHigh, minimum, increment, allowance, mpgLow, mpgHigh

    public func label(_ basis: MoveCostLineBasis) -> String {
        switch self {
        case .count: return basis == .workerTime ? "Workers" : basis == .dailyMiles ? "Billed days" : "Units"
        case .low, .high:
            let what: String = switch basis {
            case .crewTime, .workerTime: "Work minutes"
            case .day: "Billed days"
            case .month: "Billed months"
            default: "Total miles driven"
            }
            return what + (self == .high ? " · high" : "")
        case .travelLow: return "Extra travel minutes"
        case .travelHigh: return "Extra travel minutes · high"
        case .minimum: return "Minimum minutes"
        case .increment: return "Billing increment in minutes"
        case .allowance: return basis == .dailyMiles ? "Miles included per day" : "Miles included in trip"
        case .mpgLow: return "Miles per gallon"
        case .mpgHigh: return "Miles per gallon · high"
        }
    }

    public var optional: Bool { [.high, .travelHigh, .mpgHigh].contains(self) }
}

/// A change of billing method clears the fields and prices that described
/// the old unit. No hidden values can be used by the next calculation.
public struct CostLineInput: Sendable, Hashable {
    public var part: MoveCostLinePart = .wholeMove
    public var category: MoveCostCategory = .transport
    public var basis: MoveCostLineBasis = .fixed {
        didSet {
            if oldValue != basis {
                values = [:]
                rate = .init()
                recording = .unspecified
            }
        }
    }
    public var recording: HourlyRecording = .unspecified {
        didSet { if oldValue != recording { values[.increment] = nil } }
    }
    public var rate = CostInput()
    public var values: [CostField: String] = [:]

    public init() {}
    public init(_ line: MoveCostLine) {
        part = line.part
        category = line.category
        basis = line.basis.timeUnit
        recording = .rule(line)
        rate = .init(low: MoveMoney.input(line.rateLow), high: line.rateLow == line.rateHigh ? "" : MoveMoney.input(line.rateHigh))
        let raw: [CostField: Int?] = [
            .count: line.count, .low: line.low, .high: line.high == line.low ? nil : line.high,
            .travelLow: line.travelLow, .travelHigh: line.travelHigh == line.travelLow ? nil : line.travelHigh,
            .minimum: line.minimum, .increment: recording == .up ? line.increment : nil, .allowance: line.allowance,
            .mpgLow: line.mpgLow, .mpgHigh: line.mpgHigh == line.mpgLow ? nil : line.mpgHigh
        ]
        values = raw.compactMapValues { $0.map(String.init) }
    }
    public var fields: [CostField] {
        switch basis {
        case .crewTime, .workerTime:
            (basis == .workerTime ? [.count] : []) + [.low, .high, .travelLow, .travelHigh, .minimum] + (recording == .up ? [.increment] : [])
        case .day, .month: [.count, .low, .high]
        case .mile: [.low, .high, .allowance]
        case .dailyMiles: [.low, .high, .allowance, .count]
        case .fuel: [.low, .high, .mpgLow, .mpgHigh]
        default: []
        }
    }
    public func calculate() throws -> CostCalculation {
        guard let rate = try rate.cents() else { throw CostError.amount }
        var n = [CostField: Int]()
        for key in fields {
            let raw = (values[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if raw.isEmpty {
                if key.optional { continue }
                throw MoveInputError.required
            }
            guard raw.utf8.count <= 6, raw.utf8.allSatisfy({ (48...57).contains($0) }), let value = Int(raw)
            else { throw CostError.whole }
            n[key] = value
        }
        guard basis.timeUnit == basis, Set(values.keys).isSubset(of: fields) else { throw CostError.fields }
        var unit = basis
        if basis.isTime {
            switch recording {
            case .unspecified: throw CostError.recording
            case .minute: n[.increment] = 1
            case .nearest:
                n[.increment] = 15
                unit = basis == .workerTime ? .workerQuarter : .crewQuarter
            case .up:
                guard let increment = n[.increment], increment > 1 else { throw CostError.recording }
            }
        } else if recording != .unspecified { throw CostError.fields }
        return try CostCalculation(.init(category: category, part: part, basis: unit,
            rateLow: .init(amountCents: rate.lowerBound, currency: "USD"),
            rateHigh: .init(amountCents: rate.upperBound, currency: "USD"),
            count: n[.count], low: n[.low], high: n[.high] ?? n[.low],
            travelLow: n[.travelLow], travelHigh: n[.travelHigh] ?? n[.travelLow],
            minimum: n[.minimum], increment: n[.increment], allowance: n[.allowance],
            mpgLow: n[.mpgLow], mpgHigh: n[.mpgHigh] ?? n[.mpgLow]))
    }
}

/// A route is only a starting point for questions. Never infer the
/// chargeable distance from equipment mileage, addresses or GPS.
public struct RateQuestions: Sendable {
    public let note: String
    public let guide: URL?
    public let localTimeGuide: URL?

    public init(_ route: MoveRoute, miles: Int? = nil, words: RateWords = RateWords()) {
        let localHours = route == .washington && !(56...100_000).contains(miles ?? 0)
        localTimeGuide = localHours ? URL(string: "https://www.utc.wa.gov/MovingCompanies") : nil

        switch route {
        case .washington:
            let short = words(.shortWA)
            let long = words(.longWA)
            let basis = switch miles ?? 0 {
            case 1...55: short
            case 56...100_000: long
            default: short + " " + long
            }
            note = basis + " " + words(.checkWA)
            guide = URL(string: "https://www.utc.wa.gov/MovingGuide")
        case .interstate:
            note = words(.checkUS)
            guide = MoveRoute.federalGuide
        default:
            note = words(.checkRoute)
            guide = nil
        }
    }
}
