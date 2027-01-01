import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

@Suite struct DeliveryBillTests {
    private struct Cases: Decodable {
        struct Bill: Decodable {
            let bill, credit, requested, entry: String
            let linked, net, difference, creditDifference: Int?
        }
        struct Example: Decodable {
            let estimate, gross, low, high: Int
            let comparison: String
        }
        let cases: [Bill]
        let examples: [Example]
    }

    @Test func crossPlatformInvoiceNumbersAndCentIntervals() throws {
        let vectors = try VectorFixtures.decode(Cases.self, fromVector: "delivery-bill.json")
        #expect(vectors.cases.count >= 27)
        for (index, row) in vectors.cases.enumerated() {
            let input = BillInput(bill: row.bill, credit: row.credit, requested: row.requested)
            if row.entry == "invalid" {
                #expect(throws: MoveInputError.price) { try BillComparison(input, linked: row.linked) }
                continue
            }
            let value = try BillComparison(input, linked: row.linked)
            #expect(value.entry.rawValue == row.entry, "row \(index)")
            #expect(value.net == row.net && value.difference == row.difference, "row \(index)")
            #expect(value.creditDifference == row.creditDifference, "row \(index)")
            #expect(!value.checks.isEmpty && !value.readBack.contains("110%"))
        }
        #expect(vectors.examples.count >= 11)
        for row in vectors.examples {
            let example = try #require(DeliveryExample(estimate: row.estimate, gross: row.gross))
            #expect(example.low == row.low && example.high == row.high)
            #expect(example.comparison.rawValue == row.comparison)
            #expect(!example.explanation.isEmpty)
        }
        for invalid in [-1, 0, 1_000_000_000, Int.max] {
            #expect(DeliveryExample(estimate: invalid, gross: 1000) == nil)
            #expect(DeliveryExample(estimate: 1000, gross: invalid) == nil)
        }
    }

    private struct Trip {
        let device = UUID()
        let generator = HLCGenerator()
        let move = MoveProjection(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
                                  dateWindow: nil, captureIntent: nil)
        var states = ["WA", "WA"]
        var items: [ItemProjection] = []
        var events: [EventEnvelope] = []
        var board: MoveBoard {
            let homes = zip([move.originHomeId,move.destinationHomeId], states).map { id, region in
                HomeProjection(id: id, householdId: move.householdId,
                    address: Address(line1: "Private St", line2: nil, city: "Private city", region: region, postalCode: "",
                                     country: "US", latitude: nil, longitude: nil), kind: nil)
            }
            return MoveBoard(move: move, homes: homes, items: items, events: events.reversed())
        }
        var current: DeliveryContext { DeliveryContext(board, now: Date()) }
        @discardableResult mutating func save(_ action: MoveAction) throws -> UUID {
            let e = try board.record(action, context: .init(deviceId: device, hlcGenerator: generator))
            events.append(e)
            return e.streamId
        }
        func terms(type: QuoteType = .nonbinding, role: VendorRole = .carrier, amount: Int = 485000,
                   carrier: String? = nil, written: Bool = true, cash: Bool = false, blank: Bool = false) -> MoveTerms {
            .init(vendor: "Fictional firm", role: role, carrier: carrier, identifier: states[1] == "WA" ? "HG12345" : "USDOT 12345",
                  quoteType: type, total: .init(amountCents: amount, currency: "USD"),
                  deposit: .init(amountCents: 10000, currency: "USD"), pickup: nil, delivery: nil, valuation: .fullValue,
                  cancellationOn: nil, terms: "Sensitive note", written: written, surveyed: true, cashOnly: cash, blankFields: blank)
        }
        mutating func book(_ offered: MoveTerms? = nil, kind: MoveOfferRecordedKind = .agreed,
                           parent: UUID? = nil, verify: Bool = true) throws {
            let id = try save(.offer(offered ?? terms(), kind: kind, baseline: parent, document: nil))
            let offer = try #require(board.offers.last)
            try save(board.selection(offer))
            try save(.stage(.delivery))
            if verify {
                let callback = CompanyInquiry(authority: .carrierActive, phone: .same, callback: .confirmed)
                try save(.check(id, .matched, name: "Fictional firm", number: offer.value.terms.identifier, inquiry: callback))
            }
        }
        mutating func addItem(_ name: String) -> UUID {
            let id = UUID()
            let estimate = InventoryLine(name, quantity: 1)
            items.append(.init(id: id, householdId: move.householdId, homeId: move.originHomeId,
                               roomId: UUID(), label: name, category: .furniture, quantity: 1, quantityIsEstimate: false,
                               volumeRange: estimate.volume, weightRange: estimate.weight, dimensionRange: nil, fragile: false,
                               disassemblyNotes: nil, disposition: .move))
            return id
        }
    }

    private let figures = BillInput(bill: "7250", credit: "200", requested: "7050")
    private let full = Set(DeliveryQuestion.allCases)

    @Test func wholeInvoiceAndSameCarrierReceiptsExcludingTheStandaloneDemand() throws {
        for to in ["WA","OR"] {
            var trip = Trip()
            trip.states[1] = to
            let first = try trip.save(.offer(trip.terms(), kind: .estimate, baseline: nil, document: nil))
            try trip.save(.money(.payment, .init(amountCents: 25000, currency: "USD"), reason: "Before", link: .specified(first)))
            try trip.book(parent: first)
            try trip.save(.money(.refund, .init(amountCents: 5000, currency: "USD"), reason: "Private refund"))
            try trip.save(.money(.extraRequested, .init(amountCents: 240000, currency: "USD"), reason: "Surprise"))
            try trip.save(.money(.payment, .init(amountCents: 100000, currency: "USD"), reason: "Other", link: .specified(nil)))
            try trip.save(.money(.expense, .init(amountCents: 5000, currency: "USD"), reason: "Gas"))
            let original = trip.current
            #expect(original.source?.host == (to == "WA" ? "www.utc.wa.gov" : "www.fmcsa.dot.gov"))
            #expect(original.linked == 20000 && original.excluded == 1)
            #expect(original.block == nil)
            var review = DeliveryReview(original)
            review.input = figures
            let comparison = try review.comparison(on: original)
            #expect(comparison.net == 705000 && comparison.creditDifference == 0)
            #expect(comparison.readBack.contains("$7,050.00") && comparison.readBack.contains("$7,250.00"))
            for value in ["Fictional", "Private", "Sensitive", "Gas", "$2,400", "$4,850", "HG12345"] {
                #expect(!comparison.readBack.contains(value))
            }
            for skip in full {
                review.checks = full.subtracting([skip])
                #expect(review.example(on: original) == nil)
            }
            review.checks = full
            let exact = try #require(review.example(on: original))
            #expect(exact.explanation.contains("$1,915.00"))
            #expect(exact.formatted == "$5,335.00")
            review.input.requested = "7000"
            #expect(review.checks.isEmpty && review.example(on: trip.current) == nil)
            review.input = figures
            review.checks = full
            try trip.save(.money(.payment, .init(amountCents: 1, currency: "USD"), reason: "Later"))
            #expect(review.example(on: trip.current) == nil)
            #expect(throws: MoveInputError.reference) { try review.comparison(on: trip.current) }
            var again = DeliveryReview(trip.current)
            again.input = figures
            again.checks = full
            #expect(again.example(on: trip.current) == nil)
        }
    }

    @Test func theExampleNeedsAnEligibleDirectAgreementAndFreshIndependentContact() throws {
        var base = Trip()
        let offers: [(MoveTerms, DeliveryBlock)] = [
            (base.terms(type: .binding), .pricing), (base.terms(type: .bindingNotToExceed), .pricing),
            (base.terms(type: .hourly), .pricing), (base.terms(type: .unknown), .pricing),
            (base.terms(amount: 0), .agreement), (base.terms(carrier: "Another company"), .company),
            (base.terms(written: false), .agreement), (base.terms(cash: true), .paper), (base.terms(blank: true), .paper)
        ]
        for (terms, reason) in offers {
            var trip = Trip()
            try trip.book(terms)
            #expect(trip.current.block == reason)
        }
        var broker = Trip()
        try broker.book(broker.terms(role: .broker), verify: false)
        #expect(broker.current.block == .company)
        var unsigned = Trip()
        try unsigned.book(kind: .estimate)
        #expect(unsigned.current.block == .agreement)
        var unchecked = Trip()
        try unchecked.book(verify: false)
        #expect(unchecked.current.block == .company)
        let id = try #require(unchecked.current.offer?.id)
        try unchecked.save(.check(id, .discrepancy, name: nil, number: nil,
                                  inquiry: .init(authority: .carrierActive, phone: .same, callback: .denied)))
        #expect(unchecked.current.block == .company)
        let hint = PaymentContext(unchecked.board, now: Date())
        #expect(hint.reminder?.contains("did not confirm") == true)
        try base.book()
        #expect(DeliveryContext(base.board, now: Date().addingTimeInterval(31 * 86400)).block == .company)
        for states in [["WA",""],["OR","OR"],["CA","CA"],[]] {
            var trip = base
            trip.states = states
            #expect(trip.current.block == .route && trip.current.source == nil)
        }
        for stage in [MoveStageChangedStage.planning, .pickup, .transit, .closed] {
            var trip = base
            try trip.save(.stage(stage))
            #expect(trip.current.block == .stage)
        }
        try base.save(.plan(.selfMove, .household, .cost, offer: nil))
        #expect(base.current.block == .service)
    }

    @Test func recordedExceptionsBlockTheExampleButLeaveReceiptArithmetic() throws {
        var base = Trip()
        let first = base.addItem("Table")
        let second = base.addItem("Box")
        try base.book()
        let selected = try #require(base.current.offer)
        #expect(base.current.block == nil)
        for status in [MoveConditionRecordedStatus.damaged, .missing, .withheld, .received] {
            var trip = base
            try trip.save(.condition(first, .item, status, detail: nil, capture: nil))
            #expect(trip.current.block == .cargo)
            #expect(try trip.current.compare(figures).net == 705000)
            if status == .received {
                try trip.save(.condition(second, .item, .received, detail: nil, capture: nil))
                #expect(trip.current.block == nil)
            }
        }
        var revised = base
        try revised.save(.offer(base.terms(amount: 595000), kind: .proposed, baseline: selected.id, document: nil))
        #expect(revised.current.block == .revision)
        var agreed = Trip()
        let prior = try agreed.save(.offer(agreed.terms(amount: 390000), kind: .estimate, baseline: nil, document: nil))
        try agreed.book(parent: prior)
        #expect(agreed.current.block == .revision)
        var access = base
        var needs = RequirementsDraft(access.board)
        needs.selected = [.storage]
        try access.save(.requirements(needs))
        #expect(access.current.block == .scope)
        let demand = try base.save(.money(.extraRequested, .init(amountCents: 240000, currency: "USD"), reason: "Larger"))
        let size = try #require(try ShipmentReading.parse(volume: "1700", weight: ""))
        try base.save(.measurement(demand, size))
        #expect(base.current.block == .scope)
        #expect(try base.current.compare(figures).creditDifference == nil)
    }
}
