import Foundation
import HomerContracts

extension CrewBill {
    public static var blank: Self {
        .init(
            recording: .unknown, increment: nil, minimum: nil, outside: nil, drive: .unknown, wait: .unknown,
            basis: .unknown, rate: nil, workers: nil, varies: false, chargedMinutes: nil, chargedAmount: nil)
    }

    public func checkTerms() throws {
        guard CrewBillRecording.allKnown.contains(recording), CrewBillDrive.allKnown.contains(drive),
            CrewBillWait.allKnown.contains(wait), CrewBillBasis.allKnown.contains(basis),
            increment == nil || recording == .up, workers == nil || basis == .worker && !varies,
            !varies || basis == .worker, (try? validate()) != nil
        else { throw CrewError.bill }
        if let increment, let minimum, minimum % increment != 0 { throw CostError.minimum }
        for money in [rate, chargedAmount].compactMap({ $0 }) where !MoveMoney.isValid(money) {
            throw MoveInputError.price
        }
    }

    public var step: Int? {
        switch recording {
        case .minute: 1
        case .nearest: 15
        case .up: increment
        default: nil
        }
    }
}

extension CrewBillRecording {
    public var rule: HourlyRecording {
        switch self {
        case .minute: .minute
        case .nearest: .nearest
        case .up: .up
        default: .unspecified
        }
    }
    public var label: String { self == .unknown ? "Still checking" : rule.label }
}

extension CrewBillBasis {
    public var label: String {
        switch self {
        case .crew: "Whole crew per hour"
        case .worker: "Each worker per hour"
        default: "Still checking"
        }
    }
}

extension CrewBillDrive {
    public var label: String {
        switch self {
        case .include: "Included at this rate"
        case .exclude: "Excluded from this rate"
        default: "Still checking"
        }
    }
}

extension CrewBillWait {
    public var label: String { CrewBillDrive(rawValue: rawValue).label }
}

public struct CrewBillInput: Equatable, Sendable {
    public var recording: CrewBillRecording { didSet { if oldValue != recording { increment = "" } } }
    public var increment: String
    public var minimum: String
    public var outside: String
    public var drive: CrewBillDrive
    public var wait: CrewBillWait
    public var basis: CrewBillBasis {
        didSet {
            if oldValue != basis {
                workers = ""
                varies = false
                rate = ""
            }
        }
    }
    public var rate: String
    public var workers: String
    public var varies: Bool { didSet { if varies { workers = "" } } }
    public var chargedMinutes: String
    public var chargedAmount: String

    public init(_ bill: CrewBill = .blank) {
        recording = bill.recording
        increment = bill.increment.map(String.init) ?? ""
        minimum = bill.minimum.map(String.init) ?? ""
        outside = bill.outside.map(String.init) ?? ""
        drive = bill.drive
        wait = bill.wait
        basis = bill.basis
        rate = MoveMoney.input(bill.rate)
        workers = bill.workers.map(String.init) ?? ""
        varies = bill.varies
        chargedMinutes = bill.chargedMinutes.map(String.init) ?? ""
        chargedAmount = MoveMoney.input(bill.chargedAmount)
    }

    public func terms() throws -> CrewBill {
        func integer(_ input: String, range: ClosedRange<Int>, error: CostError) throws -> Int? {
            let raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty else { return nil }
            guard let n = Self.whole(raw), range.contains(n) else { throw error }
            return n
        }
        let extra = try Self.duration(outside)
        if let extra, extra > 1440 { throw CrewError.bill }
        let bill = try CrewBill(
            recording: recording,
            increment: integer(increment, range: 2...1440, error: .recording),
            minimum: Self.duration(minimum), outside: extra, drive: drive, wait: wait, basis: basis,
            rate: MoveMoney.parse(rate), workers: integer(workers, range: 1...100, error: .count),
            varies: varies, chargedMinutes: Self.duration(chargedMinutes), chargedAmount: MoveMoney.parse(chargedAmount)
        )
        try bill.checkTerms()
        return bill
    }

    private static func whole<S: StringProtocol>(_ raw: S) -> Int? {
        guard (1...6).contains(raw.utf8.count), raw.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return Int(raw)
    }

    /// A bare number is whole minutes. Decimal hours require an h.
    /// Keep both the conversion and divisibility check in integers.
    public static func duration(_ input: String) throws -> Int? {
        let raw = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !raw.isEmpty else { return nil }
        guard raw.utf8.count <= 24 else { throw CrewError.duration }
        let n: Int
        if raw.contains(":") {
            let pieces = raw.split(separator: ":", omittingEmptySubsequences: false)
            guard pieces.count == 2, pieces[0].count <= 3, pieces[1].count == 2,
                let h = whole(pieces[0]), let m = whole(pieces[1]), m < 60
            else { throw CrewError.duration }
            n = 60 * h + m
        } else if raw.hasSuffix("h") {
            let hours = raw.dropLast().trimmingCharacters(in: CharacterSet(charactersIn: " "))
            let pieces = hours.split(separator: ".", omittingEmptySubsequences: false)
            guard (1...2).contains(pieces.count), pieces[0].count <= 3,
                let h = whole(pieces[0])
            else { throw CrewError.duration }
            var extra = 0
            if pieces.count == 2 {
                guard let fraction = whole(pieces[1]) else { throw CrewError.duration }
                let scale = pieces[1].reduce(1) { value, _ in value * 10 }
                guard (fraction * 60) % scale == 0 else { throw CrewError.duration }
                extra = fraction * 60 / scale
            }
            n = h * 60 + extra
        } else {
            let digits =
                raw.hasSuffix("min") ? raw.dropLast(3).trimmingCharacters(in: CharacterSet(charactersIn: " ")) : raw
            guard let minutes = whole(digits) else { throw CrewError.duration }
            n = minutes
        }
        guard n <= 10_080 else { throw CrewError.duration }
        return n
    }
}
