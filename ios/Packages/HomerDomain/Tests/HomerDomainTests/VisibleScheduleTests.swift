import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct VisibleScheduleTests {
    typealias Field = ScheduleConcern.Field
    let company = "Company: Sound Example"
    let pickup = "Pickup date: 2028-02-29"
    let delivery = "Delivery: 2028-03-07"
    let cancel = "Cancel by: 2028-02-22"
    let back = "Return date: 2028-03-11"
    let conditions = "Terms of service"
    let price = "Total: $800\nDeposit: $100"
    let secret = "479055"
    var base: String { [company, pickup, delivery, cancel, back, price].joined(separator: "\n") }
    var source: DocumentText { document([base, conditions]) }
    private func document(_ pages: [String]) -> DocumentText {
        .init(text: SpanNormalization.joinPages(pages), pageCount: pages.count)
    }

    private func compare(
        _ pages: [Int: String], _ blocked: [Field], _ rentalBlocked: [Field], page: Int?,
        original: DocumentText? = nil
    ) throws {
        let text = original ?? source
        let evidence = AgreementPageScan(source: text, recognized: pages)
        let offer = try OfferReading(pdf: text, rendered: evidence)
        let booking = try ReservationReading(pdf: text, rendered: evidence)
        #expect(offer.dateIssues.map(\.field) == blocked)
        #expect(booking.dateIssues.map(\.field) == rentalBlocked)
        let reference = try OfferReading(pdf: text)
        let selfMove = try ReservationReading(pdf: text)
        let retained =
            offer.anchors(for: reference.terms).compactMap { $0.field.scheduleField }
            + booking.anchors(for: selfMove.terms).compactMap { $0.field.scheduleField }
        let has: [Field: Bool] = [
            .pickup: offer.terms.pickup != nil, .delivery: offer.terms.delivery != nil,
            .cancellationOn: offer.terms.cancellationOn != nil,
            .startWindow: booking.terms.startWindow != nil, .endWindow: booking.terms.endWindow != nil,
        ]
        for field in Field.allCases {
            let keep = !blocked.contains(field) && !rentalBlocked.contains(field)
            #expect(has[field] == keep, "\(field) \(pages[2] ?? "absent")")
            #expect(retained.contains(field) == keep)
        }
        for concern in offer.dateIssues + booking.dateIssues {
            #expect(concern.anchor.page == 1)
            #expect(concern.other == nil)
            #expect(concern.check == (page.map(ScheduleConcern.Check.image) ?? .incomplete))
            #expect(concern.pageToCheck == (page ?? 1))
            #expect(!concern.explanation.contains(secret) && !concern.explanation.contains("2028-"))
        }
        #expect(offer.terms.vendor == "Sound Example" && booking.terms.vendor == "Sound Example")
        if page != nil {
            #expect(offer.terms.total?.amountCents == 80000 && booking.terms.total?.amountCents == 80000)
            #expect(offer.terms.deposit?.amountCents == 10000)
        }
    }

    @Test func anImageCanVetoButCannotSupplyADate() throws {
        let cover = document([company])
        let scan = AgreementPageScan(source: cover, recognized: [1: base])
        let offer = try OfferReading(pdf: cover, rendered: scan)
        let booking = try ReservationReading(pdf: cover, rendered: scan)
        #expect(offer.terms.pickup == nil && offer.terms.delivery == nil && offer.terms.cancellationOn == nil)
        #expect(booking.terms.startWindow == nil && booking.terms.endWindow == nil)
        #expect(offer.dateIssues.isEmpty && booking.dateIssues.isEmpty)
        let attached = document([base, "Pickup postponed. Gate code \(secret)"])
        let visible = AgreementPageScan(source: attached, recognized: [1: base, 2: conditions])
        let disputed = try OfferReading(pdf: attached, rendered: visible)
        #expect(disputed.terms.pickup == nil && disputed.terms.delivery != nil)
        #expect(disputed.dateIssues.first?.other?.page == 2)
        #expect(disputed.dateIssues.first?.other?.line == 1)
        #expect(disputed.hints.allSatisfy { !$0.excerpt.contains(secret) })
    }

    @Test func eachCorrectionWithdrawsOnlyItsOwnDateEvenWhenPrivate() throws {
        let cases: [(String, [Field], [Field])] = [
            ("Recogida cancelada. Gate code \(secret)", [.pickup], [.startWindow]),
            ("Pickup date: 2028-03-02", [.pickup], [.startWindow]),
            ("Pickup date: pending", [.pickup], [.startWindow]),
            ("La entrega se aplaza.", [.delivery], []),
            ("Delivery: 2027-03-07", [.delivery], []),
            ("Delivery: 2028-03-07 to 2028-03-08", [.delivery], []),
            ("Delivery:", [.delivery], []),
            ("Cancel by: 2028-02-23", [.cancellationOn], []),
            ("New cancellation deadline 2028-02-23", [.cancellationOn], []),
            ("Return date: 2028-04-11", [], [.endWindow]),
            ("Devolución aplazada", [], [.endWindow]),
            ("Both dates tentative", [.pickup, .delivery], [.startWindow, .endWindow]),
            ("Call 206-555-0162 before pickup", [], []),
            ("Full refund if cancelled at least 7 days before the scheduled pickup date.", [], []),
            ("Cancelation fee $50 after pickup", [], []),
            ("Payment is due at delivery", [], []),
            ("Llame el día antes de la entrega.", [], []),
            (pickup, [], []),
            (delivery, [], []),
            (back, [], []),
        ]
        for (line, freight, hire) in cases {
            try compare([1: base, 2: line], freight, hire, page: 2)
            try compare([1: base + "\n" + line, 2: conditions], freight, hire, page: 1)
        }
    }
    @Test func requireACompleteReadingOnTheRightPageForTheRightField() throws {
        let all: [Field] = [.pickup, .delivery, .cancellationOn]
        let equipment: [Field] = [.startWindow, .endWindow]
        for missing in [
            [:], [1: base], [1: base, 2: "\n"], [1: base, 3: conditions],
            [1: base, 2: conditions, 3: conditions], [1: base, 2: String(repeating: "x", count: 200_000)],
        ] {
            try compare(missing, all, equipment, page: nil)
        }
        let swapped = base.replacingOccurrences(of: pickup, with: "Delivery: 2028-02-29")
            .replacingOccurrences(of: delivery, with: "Pickup date: 2028-03-07")
        try compare([1: swapped, 2: conditions], [.pickup, .delivery], [.startWindow], page: 1)
        try compare(
            [1: company + "\n" + price, 2: [pickup, delivery, cancel, back].joined(separator: "\n")], all, equipment,
            page: 1)
        let shorter = base.replacingOccurrences(of: back, with: "Delivery date: 2028-03-11")
        try compare([1: shorter, 2: conditions], [.delivery], [.endWindow], page: 1)
        let altered = document([base.replacingOccurrences(of: "Sound Example", with: "South Example"), conditions])
        let other = AgreementPageScan(source: altered, recognized: [1: base, 2: conditions])
        let copy = try OfferReading(pdf: source, rendered: other)
        #expect(copy.dateIssues.map(\.field) == all)
        #expect(copy.dateIssues.allSatisfy { $0.check == .incomplete })
        #expect(try ReservationReading(pdf: source, rendered: other).dateIssues.map(\.field) == equipment)
    }

    @Test func compareWholeWindowsAndBoundEveryPage() throws {
        let compact = "Pickup window: February 29 – March 2, 2028"
        let input = document([compact + "\n" + delivery])
        func reading(_ first: String) throws -> OfferReading {
            try OfferReading(pdf: input, rendered: .init(source: input, recognized: [1: first + "\n" + delivery]))
        }
        for matching in [compact, "Pickup: 2028-02-29 to 2028-03-02", "Pickup window: Feb 29–Mar 2, 2028"] {
            let result = try reading(matching)
            #expect(result.terms.pickup?.earliestOn.description == "2028-02-29")
            #expect(result.terms.pickup?.latestOn.description == "2028-03-02")
            #expect(result.dateIssues.isEmpty)
        }
        for bad in [
            "Pickup: 2028-02-29", "Pick up: 2028-03-02", "Pickup: 2028-03-02 to 2028-02-29",
            "Pickup: 2028-02-29 to 2028-03-03", "Pickup: 2028-02-29 to 2029-03-02", "\(compact)\nPickup: ??",
            "\(compact)\nor March 3", "\(compact)\nPi\u{202e}ckup delayed",
            Array(repeating: compact, count: 6).joined(separator: "\n"),
        ] {
            let result = try reading(bad)
            #expect(result.terms.pickup == nil && result.terms.delivery != nil, "\(bad)")
            #expect(result.dateIssues.map(\.field) == [.pickup])
        }
        for fill in [String(repeating: "a", count: 4097), String(repeating: "a\n", count: 16_385)] {
            let result = try reading(compact + "\n" + fill)
            #expect(result.dateIssues.map(\.field) == [.pickup, .delivery])
            #expect(result.dateIssues.allSatisfy { $0.limited })
        }
        let goodCount = QuotePageReview.pageLimit
        for count in [goodCount, goodCount + 1] {
            let pages = [base] + Array(repeating: conditions, count: count - 1)
            let large = document(pages)
            #expect(AgreementPageScan.needsReview(large) == (count == goodCount))
            let fields = Dictionary(uniqueKeysWithValues: pages.enumerated().map { ($0.offset + 1, $0.element) })
            let result = try OfferReading(pdf: large, rendered: .init(source: large, recognized: fields))
            #expect((result.terms.pickup != nil) == (count == goodCount))
            #expect((result.terms.total != nil) == (count == goodCount))
        }
    }
    @Test func pricesAndEquipmentDatesRemainIndependent() throws {
        let changed = [1: base, 2: "New total: $900"]
        let scan = AgreementPageScan(source: source, recognized: changed)
        let offer = try OfferReading(pdf: source, rendered: scan)
        let rental = try ReservationReading(pdf: source, rendered: scan)
        #expect(offer.terms.total == nil && rental.terms.total == nil)
        #expect(offer.dateIssues.isEmpty && rental.dateIssues.isEmpty)
        #expect(offer.terms.pickup != nil && offer.terms.delivery != nil && offer.terms.cancellationOn != nil)
        #expect(rental.terms.startWindow != nil && rental.terms.endWindow != nil)
        for (start, end) in [
            ("Delivery of empty container", "Collection date"), ("Service window", "End date"),
            ("Pickup date", "Drop-off window"), ("Job window", "Return date"),
        ] {
            let beginning = start + ": 2028-02-29"
            let last = end + ": 2028-03-07"
            let text = document([beginning, last])
            #expect(AgreementPageScan.needsReview(text))
            let ok = try ReservationReading(
                pdf: text, rendered: .init(source: text, recognized: [1: beginning, 2: last]))
            #expect(ok.terms.startWindow != nil && ok.terms.endWindow != nil)
            let wrong = try ReservationReading(
                pdf: text, rendered: .init(source: text, recognized: [1: beginning, 2: delivery]))
            #expect(wrong.terms.startWindow != nil && wrong.terms.endWindow == nil)
            #expect(wrong.dateIssues.first?.check == .image(2))
        }
        #expect(AgreementPageScan.needsReview(document([pickup])))
        #expect(AgreementPageScan.needsReview(document([cancel])))
        #expect(AgreementPageScan.needsReview(document(["Return: June 17, 2027"])))
        #expect(!AgreementPageScan.needsReview(document(["Company: Example\nVolume: 1000\nPickup city: Kent"])))
    }
}
