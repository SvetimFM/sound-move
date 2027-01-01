import Foundation
import Testing

@testable import HomerContracts

@Suite struct SeparateFixtureTests {
    @Test func nativeAndPortableChecksRoundTrip() throws {
        try FixtureRoundTrip.verify(SeparateChoice.self, directory: "SeparateChoice")
        try FixtureRoundTrip.verify(MoveSeparateRecorded.self, directory: "MoveSeparateRecorded")
        try FixtureRoundTrip.verify(SeattleSeparate.self, directory: "SeattleSeparate")
        try FixtureRoundTrip.verify(SeattleSeparateFile.self, directory: "SeattleSeparateFile")
        let sample = try #require(try FixtureRoundTrip.fixtureURLs(forType: "MoveSeparateRecorded").first)
        let event = try HomerJSON.decoder.decode(HomerEvent.self, from: Data(contentsOf: sample))
        try event.validate()
        guard case .moveSeparateRecorded(let entry) = event else {
            Issue.record("A separate arrival must not decode as a delivery or an unknown event")
            return
        }
        #expect(entry.choice == .apart && entry.previousIds.count == 1)
        let copy = try HomerJSON.decoder.decode(HomerEvent.self, from: HomerJSON.encoder.encode(event))
        #expect(copy == event)
        for url in try FixtureRoundTrip.fixtureURLs(forType: "SeattleSeparateFile") {
            let guide = try HomerJSON.decoder.decode(SeattleSeparateFile.self, from: Data(contentsOf: url))
            try guide.validate()
            #expect(guide.separate.map(\.choice) == [.here, .apart, .here, .shipment])
        }
    }
    @Test func unrecognizedChoiceDoesNotDefaultToReceipt() throws {
        let choice = try HomerJSON.decoder.decode(SeparateChoice.self, from: Data("\"received\"".utf8))
        #expect(choice == .unrecognized("received"))
        #expect(throws: (any Error).self) { try choice.validate() }
    }
}
