import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct AgreementPriceTests {
    private var examples: [String: [String]] {
        get throws { try priceCounterexamples() }
    }
    private let main = "Company: Example Movers\nTotal: $4,850\nDeposit: $200"
    private func source(_ pages: String...) -> DocumentText {
        .init(text: SpanNormalization.joinPages(pages), pageCount: pages.count)
    }

    @Test func aLaterOrEarlierPriceMayStopAnOfferOrBookingButCannotBecomeTheSuggestedPrice() throws {
        let groups = try examples
        #expect(groups.values.reduce(0) { $0 + $1.count } >= 327)
        for (key, lines) in groups {
            let total: Int? = key == "total" || key == "both" ? nil : 485_000
            let deposit: Int? = key == "deposit" || key == "both" ? nil : 20_000
            for extra in lines {
                for body in [main + "\n" + extra, extra + "\n" + main] {
                    let offer = try OfferReading(pasted: body)
                    let booking = try ReservationReading(pasted: body)
                    #expect(offer.terms.total?.amountCents == total, "Offer \(key) \(extra)")
                    #expect(offer.terms.deposit?.amountCents == deposit, "Deposit \(key) \(extra)")
                    #expect(booking.terms.total?.amountCents == total, "Booking \(key) \(extra)")
                    let accepted = try OfferReading(pasted: main).terms
                    #expect(
                        offer.anchors(for: accepted).contains { $0.field == .total } == (total != nil),
                        "Source \(key) \(extra)")
                    #expect(
                        offer.anchors(for: accepted).contains { $0.field == .deposit } == (deposit != nil),
                        "Source \(key) \(extra)")
                    #expect(booking.unresolved.contains(.total) == (total == nil), "Reservation \(key) \(extra)")
                }
            }
        }
    }
    @Test func aPlainTextReadingLocatesTheOtherPageWithoutAddingAFreeTextExcerpt() throws {
        let piece = "More instructions\nNew price $5,840.09 with a private annotation\nNo deposit required"
        let read = try OfferReading(pdf: source(main, piece))
        #expect(read.terms.vendor == "Example Movers")
        #expect(read.priceIssues.map(\.field) == [.total, .deposit])
        #expect(read.priceIssues.map(\.page) == [2, 2])
        #expect(read.priceIssues.map(\.line) == [2, 3])
        #expect(read.priceIssues.allSatisfy { !$0.explanation.contains("private") })
        #expect(read.hints.allSatisfy { !$0.excerpt.contains("private") })
        #expect(read.anchors(for: read.terms).map(\.field) == [.vendor])
        let huge = try OfferReading(pasted: main + "\nTotal: $" + String(repeating: "8", count: 400))
        #expect(huge.priceIssues.allSatisfy { $0.reason == .tooLong })
        #expect(huge.terms.total == nil && huge.terms.deposit == nil)
        let length = try OfferReading(pasted: main + String(repeating: "\n", count: 5000))
        #expect(length.terms.total == nil && length.terms.deposit == nil)
    }
    private func offer(_ source: DocumentText, rendered: [Int: String]) throws -> OfferReading {
        try OfferReading(pdf: source, rendered: .init(source: source, recognized: rendered))
    }
    private func booking(_ source: DocumentText, rendered: [Int: String]) throws -> ReservationReading {
        try ReservationReading(pdf: source, rendered: .init(source: source, recognized: rendered))
    }
    @Test func aScanCannotBeReusedForAnotherAgreementWithTheSamePriceAndLength() throws {
        let old = source(main)
        let other = source(main.replacingOccurrences(of: "Example Movers", with: "Example Shuttle"))
        let evidence = AgreementPriceScan(source: old, recognized: [1: main])
        let result = try OfferReading(pdf: other, rendered: evidence)
        #expect(result.terms.total == nil && result.terms.deposit == nil)
        #expect(result.terms.vendor == "Example Shuttle")
        #expect(try ReservationReading(pdf: other, rendered: evidence).terms.total == nil)
    }
    @Test func everyRenderedPageMattersAndAnAmountOnTheWrongPageCannotRescueAnUnsupportedReading() throws {
        let tail = "Terms and conditions"
        let pages = source(main, tail)
        let clear = try offer(pages, rendered: [1: main, 2: tail])
        #expect(clear.priceIssues.isEmpty)
        #expect(clear.terms.total?.amountCents == 485_000 && clear.terms.deposit?.amountCents == 20_000)
        let partial: [[Int: String]] = [
            [:], [1: main], [1: main, 2: "\n "], [1: main, 3: tail], [1: main, 2: tail, 3: "Other"],
        ]
        for rendered in partial {
            let reading = try offer(pages, rendered: rendered)
            #expect(reading.terms.vendor == "Example Movers")
            #expect(reading.terms.total == nil && reading.terms.deposit == nil)
            #expect(reading.priceIssues.map(\.reason) == [.missingPage, .missingPage])
            let rental = try booking(pages, rendered: rendered)
            #expect(rental.terms.total == nil && rental.terms.vendor == "Example Movers")
        }
        for page in ["New quote $6,800", "Total: $4,850.01", "TOTAL: 4850.00", "Total $4,850 per hour"] {
            let rendered = [1: main, 2: page]
            let reading = try offer(pages, rendered: rendered)
            #expect(reading.terms.total == nil, "\(page)")
            #expect(reading.terms.deposit?.amountCents == 20000)
            #expect(reading.priceIssues.first?.page == 2)
            #expect(reading.priceIssues.first?.line == nil)
            #expect(reading.anchors(for: clear.terms).map(\.field) == [.vendor, .deposit])
            #expect(try booking(pages, rendered: rendered).terms.total == nil)
        }
        let wrong = try offer(pages, rendered: [1: tail, 2: main])
        #expect(wrong.terms.total == nil && wrong.terms.deposit == nil)
        #expect(wrong.priceIssues.map(\.page) == [1, 1])
        let new = try offer(source(tail), rendered: [1: main])
        #expect(new.terms.total == nil && new.hints.isEmpty)
        let matching = try offer(pages, rendered: [1: "Total: USD 4850\nDeposit $200", 2: tail])
        #expect(matching.terms == clear.terms)
    }
    @Test func unsupportedLinesWithdrawOldPricesBeforeTheOriginalBodyIsDiscarded() throws {
        let marker = "BramblePrivate"
        let body = main + "\nUpdated quote $7,925 " + marker + "\nSin depósito\nGate code 1209"
        let mail = "From: sender@example.invalid\r\nContent-Type: text/plain; charset=UTF-8\r\n\r\n" + body
        let incoming = try [
            IncomingMessage(pasted: body), IncomingMessage(sharedText: Data(body.utf8)),
            IncomingMessage(email: Data(mail.utf8)),
        ]
        for current in incoming {
            #expect(current.offer?.terms.total == nil)
            #expect(current.reservation?.terms.total == nil)
            #expect(current.offer?.terms.deposit == nil)
            #expect(current.offer?.terms.vendor == "Example Movers")
            #expect(current.terms.map(\.line) == [1, 2, 3])
            #expect(current.terms.dropFirst().allSatisfy { $0.value == nil })
            if current.source != .pasted {
                let bytes = try current.temporaryCopy()
                let text = String(decoding: bytes, as: UTF8.self)
                for word in [marker, "1209", "7,925", "4,850", "$200", "Sin depósito"] {
                    #expect(!text.contains(word))
                }
                #expect(try IncomingMessage(temporaryCopy: bytes) == current)
            }
        }
        let kept = try IncomingMessage(pasted: main + "\n\nOn Mon, Sam wrote:\nNew quote $5,600\nSin depósito")
        #expect(kept.stoppedAtEarlierMessage)
        #expect(kept.offer?.terms.total?.amountCents == 485_000)
        #expect(kept.offer?.terms.deposit?.amountCents == 20_000)
        let good = try IncomingMessage(sharedText: Data(main.utf8))
        let bytes = try good.temporaryCopy()
        let legacy = String(decoding: bytes, as: UTF8.self).replacingOccurrences(
            of: "\"version\":3", with: "\"version\":1")
        let restored = try IncomingMessage(temporaryCopy: Data(legacy.utf8))
        #expect(restored.terms.first?.value == "Example Movers")
        #expect(restored.offer?.terms.total == nil && restored.offer?.terms.deposit == nil)
        #expect(restored.reservation?.terms.total == nil)
        #expect(try IncomingMessage(temporaryCopy: restored.temporaryCopy()) == restored)
    }
}
