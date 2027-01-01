import Foundation
import Testing

@testable import HomerContracts

@Test func unrecognizedEnumValueDecodesToUnrecognized() throws {
    let json = Data("\"robot\"".utf8)
    let kind = try HomerJSON.decoder.decode(ActorKind.self, from: json)

    guard case .unrecognized(let raw) = kind else {
        Issue.record("expected .unrecognized, got \(kind)")
        return
    }
    #expect(raw == "robot")
    #expect(kind.rawValue == "robot")
}

@Test func unrecognizedEventTypeDecodesToUnrecognized() throws {
    let json = Data(
        """
        { "type": "home.removed", "homeId": "8e0abf02-5a6f-4602-9253-cd5c52cb1895" }
        """.utf8
    )
    let event = try HomerJSON.decoder.decode(HomerEvent.self, from: json)

    guard case .unrecognized(let type, let raw) = event else {
        Issue.record("expected .unrecognized, got \(event)")
        return
    }
    #expect(type == "home.removed")
    guard case .object(let fields) = raw else {
        Issue.record("expected the raw payload to be a JSON object")
        return
    }
    #expect(fields["homeId"] == .string("8e0abf02-5a6f-4602-9253-cd5c52cb1895"))

    // Re-encoding an unrecognized case must reproduce the original payload: the app never loses
    // data just because a server shipped a newer event type.
    let reencoded = try HomerJSON.encoder.encode(event)
    let redecoded = try HomerJSON.decoder.decode(HomerEvent.self, from: reencoded)
    #expect(redecoded == event)
}

@Test func dateWindowFlexibilityLiterallySpelledUnknownDecodesToTheRealCaseNotTheFallback() throws {
    // DateWindow.flexibility has a legitimate value literally spelled "unknown". Now that the
    // generated fallback case is named `unrecognized` (not `unknown`), this value needs no
    // disambiguation: it decodes straight to `.unknown` (tools/codegen/src/emit-swift.ts).
    let legitimate = try HomerJSON.decoder.decode(DateWindowFlexibility.self, from: Data("\"unknown\"".utf8))
    #expect(legitimate == .unknown)
    #expect(legitimate.rawValue == "unknown")

    let fallback = try HomerJSON.decoder.decode(DateWindowFlexibility.self, from: Data("\"doesnotexist\"".utf8))
    guard case .unrecognized(let raw) = fallback else {
        Issue.record("expected .unrecognized, got \(fallback)")
        return
    }
    #expect(raw == "doesnotexist")
}
