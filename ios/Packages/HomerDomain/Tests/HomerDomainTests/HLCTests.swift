import Testing

@testable import HomerDomain

/// A test-only mutable box. `HLCPhysicalClock.millisNow` is `@Sendable`, so Swift 6 strict
/// concurrency forbids capturing a plain `var` in it even though these tests only ever call the
/// generator from one thread at a time; `@unchecked Sendable` here is an explicit, test-local
/// acknowledgment of that, not a claim that concurrent mutation would actually be safe.
private final class MutableMillis: @unchecked Sendable {
    var value: Int64
    init(_ value: Int64) { self.value = value }
}

@Test func nowAdvancesWithThePhysicalClock() {
    let millis = MutableMillis(1000)
    let generator = HLCGenerator(clock: HLCPhysicalClock(millisNow: { millis.value }))

    let first = generator.now()
    millis.value = 2000
    let second = generator.now()

    #expect(first == HLC(millis: 1000, counter: 0))
    #expect(second == HLC(millis: 2000, counter: 0))
    #expect(second > first)
}

@Test func nowBumpsTheCounterWhenThePhysicalClockDoesNotAdvance() {
    let millis = MutableMillis(1000)
    let generator = HLCGenerator(clock: HLCPhysicalClock(millisNow: { millis.value }))

    let a = generator.now()
    let b = generator.now()
    let c = generator.now()

    #expect(a == HLC(millis: 1000, counter: 0))
    #expect(b == HLC(millis: 1000, counter: 1))
    #expect(c == HLC(millis: 1000, counter: 2))
    #expect(a < b && b < c)
}

@Test func nowStaysMonotonicWhenThePhysicalClockGoesBackward() {
    let millis = MutableMillis(5000)
    let generator = HLCGenerator(clock: HLCPhysicalClock(millisNow: { millis.value }))

    let before = generator.now()
    millis.value = 1000  // clock stepped backward (e.g. NTP correction)
    let after = generator.now()

    #expect(after > before)
    #expect(after == HLC(millis: 5000, counter: 1))
}

@Test func receiveAdoptsALaterRemoteTimestamp() {
    let millis = MutableMillis(1000)
    let generator = HLCGenerator(clock: HLCPhysicalClock(millisNow: { millis.value }))
    _ = generator.now()  // (1000, 0)

    let remote = HLC(millis: 9000, counter: 4)
    let merged = generator.receive(remote: remote)
    #expect(merged == HLC(millis: 9000, counter: 5))

    // A subsequent local `now()` still sorts after the merged remote timestamp, even though
    // the physical clock never caught up.
    millis.value = 1000
    let next = generator.now()
    #expect(next > merged)
}

@Test func receiveStaysAheadOfAnOlderRemoteTimestamp() {
    let millis = MutableMillis(9000)
    let generator = HLCGenerator(clock: HLCPhysicalClock(millisNow: { millis.value }))
    let local = generator.now()  // (9000, 0)

    let merged = generator.receive(remote: HLC(millis: 1000, counter: 99))
    #expect(merged > local)
    #expect(merged == HLC(millis: 9000, counter: 1))
}

@Test func receiveMergesCountersWhenAllThreeTimestampsTieOnMillis() {
    let millis = MutableMillis(1000)
    let generator = HLCGenerator(clock: HLCPhysicalClock(millisNow: { millis.value }))
    _ = generator.now()  // (1000, 0)

    let merged = generator.receive(remote: HLC(millis: 1000, counter: 7))
    #expect(merged == HLC(millis: 1000, counter: 8))
}

@Test func stringValueRoundTrips() {
    let hlc = HLC(millis: 1_790_867_040_000, counter: 42)
    let string = hlc.stringValue
    #expect(string == "001790867040000:00042")
    #expect(HLC(stringValue: string) == hlc)
}

@Test func stringValueComparisonAgreesWithNumericComparison() {
    let earlier = HLC(millis: 1000, counter: 99)
    let later = HLC(millis: 1001, counter: 0)
    #expect(earlier < later)
    #expect(earlier.stringValue < later.stringValue)
}

@Test func invalidStringValuesFailToParse() {
    #expect(HLC(stringValue: "not-an-hlc") == nil)
    #expect(HLC(stringValue: "123:00001") == nil)  // millis too short
    #expect(HLC(stringValue: "001790867040000:1") == nil)  // counter too short
}
