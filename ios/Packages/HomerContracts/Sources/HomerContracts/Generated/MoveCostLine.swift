// GENERATED FILE - do not edit.
// Source: schemas/common/MoveCostLine.schema.json

import Foundation

/// One resident-entered rate calculation. Quantities are whole units. Fields that do not apply to the selected method must be null.
public struct MoveCostLine: Codable, Hashable, Sendable {
    /// Cost area to which this entry belongs.
    public let category: MoveCostCategory
    /// Stage the charge covers.
    public let part: MoveCostLinePart
    /// Unit used by the written rate. One time entry describes a single shift. Crew and worker time use whole minutes or round up. Their quarter variants round to the nearest 15 minutes. A daily allowance in a pooled mileage package does not reset a per-day cap.
    public let basis: MoveCostLineBasis
    /// Single or lower USD price per unit.
    public let rateLow: Money
    /// Upper USD price per unit. Equal to the lower price for an exact rate.
    public let rateHigh: Money
    /// Workers at an individual hourly rate, items rented per billed period, or billed days for a pooled daily allowance.
    public let count: Int?
    /// Lower work minutes, billed days or months, or actual total miles driven.
    public let low: Int?
    /// Upper work minutes, billed days or months, or actual total miles driven.
    public let high: Int?
    /// Additional billed travel minutes for this shift. Zero if included.
    public let travelLow: Int?
    /// Upper additional travel minutes for this shift.
    public let travelHigh: Int?
    /// Minimum chargeable minutes for this shift. Zero for no minimum.
    public let minimum: Int?
    /// Minutes per increment on combined work and travel, followed by the minimum. One for minute billing. Both quarter variants require 15.
    public let increment: Int?
    /// Miles included for the entire rental or per day under a pooled allowance.
    public let allowance: Int?
    /// Lower expected miles per US gallon.
    public let mpgLow: Int?
    /// Upper expected miles per US gallon.
    public let mpgHigh: Int?

    public init(category: MoveCostCategory, part: MoveCostLinePart, basis: MoveCostLineBasis, rateLow: Money, rateHigh: Money, count: Int?, low: Int?, high: Int?, travelLow: Int?, travelHigh: Int?, minimum: Int?, increment: Int?, allowance: Int?, mpgLow: Int?, mpgHigh: Int?) {
        self.category = category
        self.part = part
        self.basis = basis
        self.rateLow = rateLow
        self.rateHigh = rateHigh
        self.count = count
        self.low = low
        self.high = high
        self.travelLow = travelLow
        self.travelHigh = travelHigh
        self.minimum = minimum
        self.increment = increment
        self.allowance = allowance
        self.mpgLow = mpgLow
        self.mpgHigh = mpgHigh
    }

    private enum CodingKeys: String, CodingKey {
        case category
        case part
        case basis
        case rateLow
        case rateHigh
        case count
        case low
        case high
        case travelLow
        case travelHigh
        case minimum
        case increment
        case allowance
        case mpgLow
        case mpgHigh
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.category = try container.decode(MoveCostCategory.self, forKey: .category)
        self.part = try container.decode(MoveCostLinePart.self, forKey: .part)
        self.basis = try container.decode(MoveCostLineBasis.self, forKey: .basis)
        self.rateLow = try container.decode(Money.self, forKey: .rateLow)
        self.rateHigh = try container.decode(Money.self, forKey: .rateHigh)
        self.count = try container.decodeIfPresent(Int.self, forKey: .count)
        self.low = try container.decodeIfPresent(Int.self, forKey: .low)
        self.high = try container.decodeIfPresent(Int.self, forKey: .high)
        self.travelLow = try container.decodeIfPresent(Int.self, forKey: .travelLow)
        self.travelHigh = try container.decodeIfPresent(Int.self, forKey: .travelHigh)
        self.minimum = try container.decodeIfPresent(Int.self, forKey: .minimum)
        self.increment = try container.decodeIfPresent(Int.self, forKey: .increment)
        self.allowance = try container.decodeIfPresent(Int.self, forKey: .allowance)
        self.mpgLow = try container.decodeIfPresent(Int.self, forKey: .mpgLow)
        self.mpgHigh = try container.decodeIfPresent(Int.self, forKey: .mpgHigh)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(category, forKey: .category)
        try container.encode(part, forKey: .part)
        try container.encode(basis, forKey: .basis)
        try container.encode(rateLow, forKey: .rateLow)
        try container.encode(rateHigh, forKey: .rateHigh)
        try container.encode(count, forKey: .count)
        try container.encode(low, forKey: .low)
        try container.encode(high, forKey: .high)
        try container.encode(travelLow, forKey: .travelLow)
        try container.encode(travelHigh, forKey: .travelHigh)
        try container.encode(minimum, forKey: .minimum)
        try container.encode(increment, forKey: .increment)
        try container.encode(allowance, forKey: .allowance)
        try container.encode(mpgLow, forKey: .mpgLow)
        try container.encode(mpgHigh, forKey: .mpgHigh)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.category
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/category")
            }
        }
        do {
            let v0 = self.part
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/part")
            }
        }
        do {
            let v0 = self.basis
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/basis")
            }
        }
        do {
            let v0 = self.rateLow
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/rateLow")
            }
        }
        do {
            let v0 = self.rateHigh
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/rateHigh")
            }
        }
        if let v0 = self.count {
            if v0 < 1 {
                throw ValidationError(pointer: "/count", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 366 {
                throw ValidationError(pointer: "/count", keyword: "maximum", message: "must be <= 366, got \(v0)")
            }
        }
        if let v0 = self.low {
            if v0 < 0 {
                throw ValidationError(pointer: "/low", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100000 {
                throw ValidationError(pointer: "/low", keyword: "maximum", message: "must be <= 100000, got \(v0)")
            }
        }
        if let v0 = self.high {
            if v0 < 0 {
                throw ValidationError(pointer: "/high", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100000 {
                throw ValidationError(pointer: "/high", keyword: "maximum", message: "must be <= 100000, got \(v0)")
            }
        }
        if let v0 = self.travelLow {
            if v0 < 0 {
                throw ValidationError(pointer: "/travelLow", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 10080 {
                throw ValidationError(pointer: "/travelLow", keyword: "maximum", message: "must be <= 10080, got \(v0)")
            }
        }
        if let v0 = self.travelHigh {
            if v0 < 0 {
                throw ValidationError(pointer: "/travelHigh", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 10080 {
                throw ValidationError(pointer: "/travelHigh", keyword: "maximum", message: "must be <= 10080, got \(v0)")
            }
        }
        if let v0 = self.minimum {
            if v0 < 0 {
                throw ValidationError(pointer: "/minimum", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 10080 {
                throw ValidationError(pointer: "/minimum", keyword: "maximum", message: "must be <= 10080, got \(v0)")
            }
        }
        if let v0 = self.increment {
            if v0 < 1 {
                throw ValidationError(pointer: "/increment", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 1440 {
                throw ValidationError(pointer: "/increment", keyword: "maximum", message: "must be <= 1440, got \(v0)")
            }
        }
        if let v0 = self.allowance {
            if v0 < 0 {
                throw ValidationError(pointer: "/allowance", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100000 {
                throw ValidationError(pointer: "/allowance", keyword: "maximum", message: "must be <= 100000, got \(v0)")
            }
        }
        if let v0 = self.mpgLow {
            if v0 < 1 {
                throw ValidationError(pointer: "/mpgLow", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 150 {
                throw ValidationError(pointer: "/mpgLow", keyword: "maximum", message: "must be <= 150, got \(v0)")
            }
        }
        if let v0 = self.mpgHigh {
            if v0 < 1 {
                throw ValidationError(pointer: "/mpgHigh", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 150 {
                throw ValidationError(pointer: "/mpgHigh", keyword: "maximum", message: "must be <= 150, got \(v0)")
            }
        }
    }
}
