// GENERATED FILE - do not edit.
// Source: schemas/common/MoveCostLine.schema.json

import Foundation

/// Unit used by the written rate. One time entry describes a single shift. Crew and worker time use whole minutes or round up. Their quarter variants round to the nearest 15 minutes. A daily allowance in a pooled mileage package does not reset a per-day cap.
public enum MoveCostLineBasis: Codable, Hashable, Sendable {
    case fixed
    case crewTime
    case workerTime
    case crewQuarter
    case workerQuarter
    case day
    case month
    case mile
    case dailyMiles
    case fuel
    case unrecognized(String)

    public static let allKnown: [MoveCostLineBasis] = [.fixed, .crewTime, .workerTime, .crewQuarter, .workerQuarter, .day, .month, .mile, .dailyMiles, .fuel]

    public var rawValue: String {
        switch self {
        case .fixed: return "fixed"
        case .crewTime: return "crew_time"
        case .workerTime: return "worker_time"
        case .crewQuarter: return "crew_quarter"
        case .workerQuarter: return "worker_quarter"
        case .day: return "day"
        case .month: return "month"
        case .mile: return "mile"
        case .dailyMiles: return "daily_miles"
        case .fuel: return "fuel"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "fixed": self = .fixed
        case "crew_time": self = .crewTime
        case "worker_time": self = .workerTime
        case "crew_quarter": self = .crewQuarter
        case "worker_quarter": self = .workerQuarter
        case "day": self = .day
        case "month": self = .month
        case "mile": self = .mile
        case "daily_miles": self = .dailyMiles
        case "fuel": self = .fuel
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoveCostLineBasis(rawValue: raw)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    /// An unrecognized value is always invalid to write, even though decoding it succeeds
    /// (schemas/README.md "Validation in each language"): a case this app version does not
    /// know cannot have been a value it chose deliberately.
    public func validate() throws {
        if case .unrecognized(let raw) = self {
            throw ValidationError(pointer: "", keyword: "enum", message: "unrecognized value \(raw)")
        }
    }
}
