import Foundation
import Testing

@testable import HomerContracts

/// schemas/README.md rule 7: `date-time` is UTC ISO-8601 with exactly three fractional digits on
/// the wire. HomerJSON's encoder must always write exactly three digits, computed by rounding to
/// the nearest millisecond rather than letting a formatter render the Date's fractional seconds
/// as text (which can truncate: .842 rendering as .841) - these tests decode a fractional
/// timestamp and check the RE-ENCODED STRING matches exactly, not just that the decoded Date
/// values are equal.
private struct Wrapper: Codable {
    let occurredAt: Date
}

private func roundTrip(_ raw: String) throws -> String {
    let json = Data("{\"occurredAt\":\"\(raw)\"}".utf8)
    let decoded = try HomerJSON.decoder.decode(Wrapper.self, from: json)
    let encoded = try HomerJSON.encoder.encode(decoded)
    let object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
    guard let occurredAt = object?["occurredAt"] as? String else {
        Issue.record("encoded payload had no string occurredAt")
        return ""
    }
    return occurredAt
}

@Test func millisecond842RoundTripsExactly() throws {
    #expect(try roundTrip("2026-06-17T09:30:00.842Z") == "2026-06-17T09:30:00.842Z")
}

@Test func millisecond001RoundTripsExactly() throws {
    #expect(try roundTrip("2026-06-17T09:30:00.001Z") == "2026-06-17T09:30:00.001Z")
}

@Test func millisecond999RoundTripsExactly() throws {
    #expect(try roundTrip("2026-06-17T09:30:00.999Z") == "2026-06-17T09:30:00.999Z")
}

@Test func wholeSecondsAreAcceptedOnDecodeAndGainThreeFractionalDigitsOnEncode() throws {
    #expect(try roundTrip("2026-06-17T09:30:00Z") == "2026-06-17T09:30:00.000Z")
}

@Test func decodingTwiceAfterEncodingPreservesTheExactInstant() throws {
    let json = Data("{\"occurredAt\":\"2026-06-17T09:30:00.842Z\"}".utf8)
    let decoded = try HomerJSON.decoder.decode(Wrapper.self, from: json)
    let encoded = try HomerJSON.encoder.encode(decoded)
    let redecoded = try HomerJSON.decoder.decode(Wrapper.self, from: encoded)
    #expect(decoded.occurredAt == redecoded.occurredAt)
}
