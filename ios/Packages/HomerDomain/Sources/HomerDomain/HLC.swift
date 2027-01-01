import Foundation

/// A hybrid logical clock timestamp: milliseconds since epoch plus a logical counter, encoded as
/// `EventEnvelope.hlc` (`^[0-9]{15}:[0-9]{5}$`) so plain string comparison sorts the same as
/// comparing (millis, counter). Events are ordered by (hlc, deviceId, id); see
/// docs/architecture/domain-model.md and `EventOrder`.
public struct HLC: Hashable, Sendable, Comparable, CustomStringConvertible {
    public let millis: Int64
    public let counter: Int32

    public init(millis: Int64, counter: Int32) {
        self.millis = millis
        self.counter = counter
    }

    /// The wire encoding: 15-digit zero-padded milliseconds, a colon, then a 5-digit zero-padded
    /// counter. Both widths are fixed, so lexicographic string comparison of two values in this
    /// format always agrees with comparing (millis, counter) numerically.
    ///
    /// Builds the string by hand rather than with `String(format:)`: `%d` assumes a 32-bit int,
    /// and `millis` (milliseconds since epoch) is well past `Int32.max`, so formatting it with
    /// `%d` silently truncates to the wrong, sometimes-negative number.
    public var stringValue: String {
        "\(Self.zeroPadded(millis, to: 15)):\(Self.zeroPadded(Int64(counter), to: 5))"
    }

    private static func zeroPadded(_ value: Int64, to width: Int) -> String {
        let digits = String(value)
        guard digits.count < width else { return digits }
        return String(repeating: "0", count: width - digits.count) + digits
    }

    /// Parses the wire encoding. Returns `nil` for anything that doesn't match
    /// `^[0-9]{15}:[0-9]{5}$` (strict on write; this is mainly used by tests and by code that
    /// re-derives an `HLC` from an already-`validate()`d envelope).
    public init?(stringValue: String) {
        let parts = stringValue.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
            parts[0].count == 15, parts[1].count == 5,
            parts[0].allSatisfy(\.isASCIIDigit), parts[1].allSatisfy(\.isASCIIDigit),
            let millis = Int64(parts[0]), let counter = Int32(parts[1])
        else {
            return nil
        }
        self.millis = millis
        self.counter = counter
    }

    public static func < (lhs: HLC, rhs: HLC) -> Bool {
        (lhs.millis, lhs.counter) < (rhs.millis, rhs.counter)
    }

    public var description: String { stringValue }
}

extension Character {
    fileprivate var isASCIIDigit: Bool { isASCII && isNumber }
}

/// An injectable source of wall-clock milliseconds, so `HLCGenerator` is deterministic in tests.
public struct HLCPhysicalClock: Sendable {
    private let millisNow: @Sendable () -> Int64

    public init(millisNow: @escaping @Sendable () -> Int64) {
        self.millisNow = millisNow
    }

    public func now() -> Int64 { millisNow() }

    /// The device's real clock, rounded to the nearest millisecond.
    public static let system = HLCPhysicalClock {
        Int64((Date().timeIntervalSince1970 * 1000).rounded())
    }
}

/// Generates monotonically increasing `HLC` values for one device, per the standard hybrid
/// logical clock algorithm (Kulkarni et al.): `now()` advances the counter whenever the physical
/// clock hasn't moved forward (including when it goes backward), and `receive(remote:)` merges
/// in a remote device's timestamp so causality across devices is preserved without a server.
///
/// Thread-safe (an internal lock guards the mutable `last` value) so one generator can be shared
/// across concurrent writers; `@unchecked Sendable` because the lock is what makes that safe, not
/// anything the compiler can verify.
public final class HLCGenerator: @unchecked Sendable {
    private let clock: HLCPhysicalClock
    private let lock = NSLock()
    private var last: HLC

    public init(clock: HLCPhysicalClock = .system, startingAt initial: HLC = HLC(millis: 0, counter: 0)) {
        self.clock = clock
        self.last = initial
    }

    /// The next local timestamp. Strictly greater than every value this generator has returned.
    @discardableResult
    public func now() -> HLC {
        lock.lock()
        defer { lock.unlock() }
        let physical = clock.now()
        if physical > last.millis {
            last = HLC(millis: physical, counter: 0)
        } else {
            // The physical clock hasn't advanced past our last timestamp (including if it went
            // backward): bump the counter instead, so the result is still strictly greater.
            last = HLC(millis: last.millis, counter: last.counter + 1)
        }
        return last
    }

    /// Merges in a timestamp received from another device (for example attached to a fetched
    /// event), advancing this generator so every subsequent local `now()` sorts after it.
    @discardableResult
    public func receive(remote: HLC) -> HLC {
        lock.lock()
        defer { lock.unlock() }
        let physical = clock.now()
        let maxMillis = Swift.max(last.millis, remote.millis, physical)
        let newCounter: Int32
        if maxMillis == last.millis && maxMillis == remote.millis {
            newCounter = Swift.max(last.counter, remote.counter) + 1
        } else if maxMillis == last.millis {
            newCounter = last.counter + 1
        } else if maxMillis == remote.millis {
            newCounter = remote.counter + 1
        } else {
            newCounter = 0
        }
        last = HLC(millis: maxMillis, counter: newCounter)
        return last
    }
}
