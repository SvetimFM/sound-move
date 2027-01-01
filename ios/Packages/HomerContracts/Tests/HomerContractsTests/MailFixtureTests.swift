import Foundation
import Testing

@testable import HomerContracts

@Suite struct MailFixtureTests {
    @Test func mailSnapshotsHaveAFixedVocabularyAndSeparateEnvelope() throws {
        try FixtureRoundTrip.verify(MailReviewStep.self, directory: "MailReviewStep")
        try FixtureRoundTrip.verify(SeattleMailFile.self, directory: "SeattleMailFile")
        try FixtureRoundTrip.verify(MoveMailReviewed.self, directory: "MoveMailReviewed")
        var combinations = Set<[MailReviewStep]>()
        for url in try FixtureRoundTrip.fixtureURLs(forType: "SeattleMailFile") {
            let copy = try HomerJSON.decoder.decode(SeattleMailFile.self, from: Data(contentsOf: url))
            try copy.validate()
            #expect(copy.format == "homer.seattle/10")
            #expect(copy.move.done.contains("address") == (copy.mail.count == 3))
            combinations.insert(copy.mail)
        }
        #expect(combinations == Set([[.post, .records], [.post, .senders, .records], [.senders]]))
        for url in try FixtureRoundTrip.fixtureURLs(forType: "MoveMailReviewed") {
            let event = try HomerJSON.decoder.decode(HomerEvent.self, from: Data(contentsOf: url))
            try event.validate()
            guard case .moveMailReviewed(let review) = event else {
                Issue.record("A mail review is a separate household event")
                return
            }
            #expect(!review.whole || review.steps.isEmpty)
            let reopened = try HomerJSON.decoder.decode(HomerEvent.self, from: HomerJSON.encoder.encode(event))
            #expect(reopened == event)
        }
    }

    @Test func unknownSenderCannotTurnIntoAReviewStep() throws {
        let result = try HomerJSON.decoder.decode(MailReviewStep.self, from: Data("\"coverage\"".utf8))
        #expect(result == .unrecognized("coverage"))
        #expect(throws: (any Error).self) { try result.validate() }
    }
}
