import Foundation
import HomerDomain
import Testing

@Suite struct PaymentReviewTests {
    private struct Vectors: Decodable {
        struct Row: Decodable { let input: String; let keys: [String] }
        let cases: [Row]
    }

    @Test func wordsCannotConfirmPaymentFactsOrCreateAnAction() throws {
        let rows = try VectorFixtures.decode(Vectors.self, fromVector: "payment-topics.json").cases
        #expect(rows.count >= 28)
        var review = PaymentReview()
        #expect(review.feedback == nil)
        for (n, row) in rows.enumerated() {
            review.review(row.input)
            #expect(review.matches?.map(\.rawValue) == row.keys, "case \(n)")
            #expect(review.chosen.isEmpty)
            #expect(review.feedback == (row.keys.isEmpty ? PaymentGuide.none : PaymentGuide.limits))
            #expect(review.topics.count == PaymentTopic.allCases.count)
            #expect(Set(review.topics).count == review.topics.count)
            #expect(review.topics.prefix(row.keys.count).map(\.rawValue) == row.keys)
        }
    }

    @Test func aNewExcerptDoesNotChooseOrUnchooseAnythingForYou() {
        var review = PaymentReview()
        review.chosen = [.hold]
        review.review("Pay cash")
        #expect(review.matches == [.cash])
        #expect(review.chosen == [.hold])
        review.review(String(repeating: "€", count: 1366))
        #expect(review.matches == nil)
        #expect(review.feedback == PaymentGuide.tooLong)
        #expect(review.chosen == [.hold])
        review.review(String(repeating: " ", count: 4087) + "Cash only")
        #expect(review.matches == [.cash])
        #expect(!review.tooLong)
        review = PaymentReview()
        #expect(review.matches == nil && review.chosen.isEmpty)
    }

    @Test func recoveryStartsWithTheProviderAndDoesNotRequireVerification() {
        #expect(PaymentGuide.sent.contains("provider now"))
        #expect(PaymentGuide.preserve.contains("uncertain"))
        #expect(PaymentRecovery.allCases.count == 8)
        #expect(PaymentGuide.Sources.report.host == "reportfraud.ftc.gov")
        #expect(PaymentGuide.Sources.recover.host == "consumer.ftc.gov")
        for method in PaymentRecovery.allCases {
            #expect(!method.action.contains("https:") && method.action.count > 40)
        }
    }
}
