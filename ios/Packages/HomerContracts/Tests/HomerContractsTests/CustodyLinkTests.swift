import Foundation
import Testing

@testable import HomerContracts

@Test func custodyLinkFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(CustodyLink.self, directory: "CustodyLink")
}

@Test func anEventFromThePreviousVersionHasNoLink() throws {
    let fixtures = try FixtureRoundTrip.fixtureURLs(forType: "EventEnvelope")
    let url = try #require(fixtures.first { $0.lastPathComponent == "document_received.json" })
    let current = try Data(contentsOf: url)
    let expected = try HomerJSON.decoder.decode(EventEnvelope.self, from: current)
    var fields = try #require(JSONSerialization.jsonObject(with: current) as? [String: Any])
    fields.removeValue(forKey: "custodyLink")
    let legacy = try JSONSerialization.data(withJSONObject: fields)
    let old = try HomerJSON.decoder.decode(EventEnvelope.self, from: legacy)
    #expect(old == expected && old.custodyLink == nil)
    try old.validate()
}
