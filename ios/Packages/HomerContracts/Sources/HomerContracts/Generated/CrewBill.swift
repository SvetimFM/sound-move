// GENERATED FILE - do not edit.
// Source: schemas/common/CrewBill.schema.json

import Foundation

/// Partial written terms and base time charge as reported by the resident. No connection to the payment ledger.
public struct CrewBill: Codable, Hashable, Sendable {
    /// How the written terms record time.
    public let recording: CrewBillRecording
    /// Only for explicit round-up. Other methods use no input here.
    public let increment: Int?
    /// Minimum in minutes. Enter zero explicitly for none.
    public let minimum: Int?
    /// Additional travel minutes beyond the log, zero if none, null if unclear.
    public let outside: Int?
    /// Whether the observed drive is included in this time rate.
    public let drive: CrewBillDrive
    /// Whether waiting is included in this time rate.
    public let wait: CrewBillWait
    /// The rate covers the whole crew, one worker or is unclear.
    public let basis: CrewBillBasis
    /// One written hourly price, when known.
    public let rate: Money?
    /// Constant number of people at the stated per-person rate.
    public let workers: Int?
    /// Crew size changed during per-person work.
    public let varies: Bool
    /// Duration on the base time line of the bill.
    public let chargedMinutes: Int?
    /// Base time charge only, excluding separate fees, tips and credits.
    public let chargedAmount: Money?

    public init(recording: CrewBillRecording, increment: Int?, minimum: Int?, outside: Int?, drive: CrewBillDrive, wait: CrewBillWait, basis: CrewBillBasis, rate: Money?, workers: Int?, varies: Bool, chargedMinutes: Int?, chargedAmount: Money?) {
        self.recording = recording
        self.increment = increment
        self.minimum = minimum
        self.outside = outside
        self.drive = drive
        self.wait = wait
        self.basis = basis
        self.rate = rate
        self.workers = workers
        self.varies = varies
        self.chargedMinutes = chargedMinutes
        self.chargedAmount = chargedAmount
    }

    private enum CodingKeys: String, CodingKey {
        case recording
        case increment
        case minimum
        case outside
        case drive
        case wait
        case basis
        case rate
        case workers
        case varies
        case chargedMinutes
        case chargedAmount
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.recording = try container.decode(CrewBillRecording.self, forKey: .recording)
        self.increment = try container.decodeIfPresent(Int.self, forKey: .increment)
        self.minimum = try container.decodeIfPresent(Int.self, forKey: .minimum)
        self.outside = try container.decodeIfPresent(Int.self, forKey: .outside)
        self.drive = try container.decode(CrewBillDrive.self, forKey: .drive)
        self.wait = try container.decode(CrewBillWait.self, forKey: .wait)
        self.basis = try container.decode(CrewBillBasis.self, forKey: .basis)
        self.rate = try container.decodeIfPresent(Money.self, forKey: .rate)
        self.workers = try container.decodeIfPresent(Int.self, forKey: .workers)
        self.varies = try container.decode(Bool.self, forKey: .varies)
        self.chargedMinutes = try container.decodeIfPresent(Int.self, forKey: .chargedMinutes)
        self.chargedAmount = try container.decodeIfPresent(Money.self, forKey: .chargedAmount)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(recording, forKey: .recording)
        try container.encode(increment, forKey: .increment)
        try container.encode(minimum, forKey: .minimum)
        try container.encode(outside, forKey: .outside)
        try container.encode(drive, forKey: .drive)
        try container.encode(wait, forKey: .wait)
        try container.encode(basis, forKey: .basis)
        try container.encode(rate, forKey: .rate)
        try container.encode(workers, forKey: .workers)
        try container.encode(varies, forKey: .varies)
        try container.encode(chargedMinutes, forKey: .chargedMinutes)
        try container.encode(chargedAmount, forKey: .chargedAmount)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.recording
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/recording")
            }
        }
        if let v0 = self.increment {
            if v0 < 2 {
                throw ValidationError(pointer: "/increment", keyword: "minimum", message: "must be >= 2, got \(v0)")
            }
            if v0 > 1440 {
                throw ValidationError(pointer: "/increment", keyword: "maximum", message: "must be <= 1440, got \(v0)")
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
        if let v0 = self.outside {
            if v0 < 0 {
                throw ValidationError(pointer: "/outside", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 1440 {
                throw ValidationError(pointer: "/outside", keyword: "maximum", message: "must be <= 1440, got \(v0)")
            }
        }
        do {
            let v0 = self.drive
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/drive")
            }
        }
        do {
            let v0 = self.wait
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/wait")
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
        if let v0 = self.rate {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/rate")
            }
        }
        if let v0 = self.workers {
            if v0 < 1 {
                throw ValidationError(pointer: "/workers", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 100 {
                throw ValidationError(pointer: "/workers", keyword: "maximum", message: "must be <= 100, got \(v0)")
            }
        }
        if let v0 = self.chargedMinutes {
            if v0 < 0 {
                throw ValidationError(pointer: "/chargedMinutes", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 10080 {
                throw ValidationError(pointer: "/chargedMinutes", keyword: "maximum", message: "must be <= 10080, got \(v0)")
            }
        }
        if let v0 = self.chargedAmount {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/chargedAmount")
            }
        }
    }
}
