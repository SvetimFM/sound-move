import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct TermsReviewTests {
    private let old = "Company: Example Carrier\nTotal: $4,850\nPickup: 06/17/2027\nDelivery: 6/22/2027 to 6/25/2027"
    private let new =
        "Company: Example Carrier\nTotal: $5,220\nPickup: 06/17/2027 to 6/19/2027\nDelivery: 6/22/2027 to 7/02/2027"

    private func offer(
        _ text: String, kind: MoveOfferRecordedKind = .estimate, prior: UUID? = nil,
        withSource: Bool = true
    ) throws -> MoveAction {
        let reading = try OfferReading(pasted: text)
        return .offer(
            reading.terms, kind: kind, baseline: prior, document: nil,
            anchors: withSource ? reading.anchors(for: reading.terms) : [])
    }
    private func commit(
        _ h: SeattleTestMove, _ action: MoveAction, _ review: TermsReview,
        _ measurement: ShipmentReading? = nil
    ) throws {
        try h.store.saveMoveAction(
            action, moveID: h.moveID, householdID: h.householdID, context: h.command(),
            custody: h.command(), measurement: measurement, review: review)
    }
    @Test func sourceDatePriceKindAndBaselineAreAllPartOfTheSameReview() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let a = try h.act(offer(old))
        let b = try h.act(offer(old))
        try h.act(.plan(.professional, .household, .timing, offer: a))
        let prior = try h.board
        let proposed = try offer(new, kind: .proposed, prior: a)
        let receipt = try TermsReview(proposed, on: prior)
        let inputs = try [
            offer(new, kind: .proposed, prior: b), offer(new, kind: .agreed, prior: a),
            offer(new, kind: .proposed, prior: nil), offer(new, kind: .proposed, prior: a, withSource: false),
            offer(new.replacingOccurrences(of: "$5,220", with: "$5,220.01"), kind: .proposed, prior: a),
            offer(new.replacingOccurrences(of: "7/02/2027", with: "7/02/2028"), kind: .proposed, prior: a),
            offer("\n" + new, kind: .proposed, prior: a),
        ]
        for action in inputs {
            #expect(throws: MoveInputError.reference) { try commit(h, action, receipt) }
        }
        let size = try #require(try ShipmentReading.parse(volume: "1700", weight: ""))
        #expect(throws: MoveInputError.reference) { try commit(h, proposed, receipt, size) }
        #expect(try h.board.entries.count == prior.entries.count)
        try h.add("Kitchen chair")
        try commit(h, proposed, receipt)
        let result = try h.board
        #expect(result.offers.count == 3)
        #expect(result.offers.last?.value.kind == .proposed)
        #expect(result.offers.last?.value.baselineId == a)
        #expect(result.selected?.id == a)
        #expect(result.pickup == prior.pickup && result.delivery == prior.delivery)
        #expect(result.bookings.isEmpty && result.charges.isEmpty)
    }
    @Test func latestShipmentAndBuildingAccessAreRecheckedInsideTheTransaction() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let id = try h.act(offer(old))
        let pending = try offer(new, kind: .proposed, prior: id)
        let receipt = try TermsReview(pending, on: h.board)
        let size = try #require(try ShipmentReading.parse(volume: "1240", weight: ""))
        try h.act(.measurement(id, size))
        #expect(throws: MoveInputError.reference) { try commit(h, pending, receipt) }
        let corrected = try TermsReview(pending, on: h.board)
        let date = CalendarDate(year: 2027, month: 6, day: 17)
        try h.act(.book(.elevatorOrigin, "Elevator", date, date))
        #expect(throws: MoveInputError.reference) { try commit(h, pending, corrected) }
        let now = try TermsReview(pending, on: h.board)
        try h.act(.delete(id))
        #expect(throws: MoveInputError.reference) { try commit(h, pending, now) }
        #expect(try h.board.offers.isEmpty)
    }
    @Test func aDifferentPDFOrRemovedSourceDoesNotInheritConfirmation() async throws {
        let h = try SeattleTestMove(HouseholdStore())
        func store(_ pdf: Data) throws -> UUID {
            let doc = try DocumentCommands.recordDocumentReceived(
                householdId: h.householdID, moveId: h.moveID,
                sha256: DocumentBlobStore.sha256Hex(pdf), pageCount: 1, byteCount: pdf.count, channel: .fileImport,
                receivedAt: Date(), context: h.command())
            try h.store.append([doc])
            return doc.streamId
        }
        let data = TextPDFRenderer.render(title: "Estimate", bodyText: old)
        let a = try store(data)
        let b = try store(TextPDFRenderer.render(title: "Agreement", bodyText: old))
        let result = try await LocalAgreementReview.read(data)
        func entry(_ id: UUID) -> MoveAction {
            .offer(
                result.terms, kind: .estimate, baseline: nil, document: id, anchors: result.anchors(for: result.terms))
        }
        let receipt = try TermsReview(entry(a), on: h.board)
        #expect(throws: MoveInputError.reference) { try commit(h, entry(b), receipt) }
        let remove = try DocumentCommands.deleteDocument(
            householdId: h.householdID, documentId: a, context: h.command())
        try h.store.append([remove])
        #expect(throws: MoveInputError.reference) { try commit(h, entry(a), receipt) }
        #expect(try h.board.offers.isEmpty)
    }
    @Test func truckAndLaborReservationsDoNotBorrowApprovalOrOutrunDateChanges() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let other = try SeattleTestMove(HouseholdStore())
        let text = "Company: Example Transport\nService: Truck\nPickup date: 04/24/2027\nTotal: $300"
        func record(_ input: String) throws -> MoveAction {
            let read = try ReservationReading(pasted: input)
            return .reservation(read.terms, supersedes: nil, document: nil, anchors: read.anchors(for: read.terms))
        }
        let truck = try record(text)
        let receipt = try TermsReview(truck, on: h.board)
        #expect(throws: MoveInputError.reference) { try commit(other, truck, receipt) }
        for change in [
            text.replacingOccurrences(of: "Truck", with: "Labor"),
            text.replacingOccurrences(of: "04/24", with: "04/23"),
            text.replacingOccurrences(of: "$300", with: "$300.01"),
        ] {
            #expect(throws: MoveInputError.reference) { try commit(h, record(change), receipt) }
        }
        let date = CalendarDate(year: 2027, month: 4, day: 25)
        try h.act(.book(.pickup, "Pickup", date, date))
        #expect(throws: MoveInputError.reference) { try commit(h, truck, receipt) }
        #expect(try h.board.reservations.isEmpty)
        try commit(h, truck, TermsReview(truck, on: h.board))
        #expect(try h.board.reservations.count == 1)
    }
}

extension TermsReviewTests {
    @Test func onlyReceiptsOnThisRevisionBranchCanChangeTheCreditPreview() throws {
        let h = try SeattleTestMove(HouseholdStore())
        func terms(_ number: String) -> MoveTerms {
            MoveTerms(
                vendor: "Example Ferry", role: .carrier, carrier: nil, identifier: number, quoteType: .binding,
                total: .init(amountCents: 485000, currency: "USD"), deposit: nil, pickup: nil, delivery: nil,
                valuation: .fullValue,
                cancellationOn: nil, terms: nil, written: true, surveyed: true, cashOnly: false, blankFields: false)
        }
        func money(_ kind: MoveMoneyRecordedKind, _ id: UUID?, _ cents: Int) throws -> UUID {
            try h.act(
                .money(kind, .init(amountCents: cents, currency: "USD"), reason: "Private note", link: .specified(id)))
        }
        let first = try h.act(.offer(terms("HG00026"), kind: .estimate, baseline: nil, document: nil))
        let other = try h.act(.offer(terms("HG00026"), kind: .estimate, baseline: nil, document: nil))
        try h.act(.plan(.professional, .shared, .cost, offer: first))
        let pending = MoveAction.offer(terms("HG00027"), kind: .agreed, baseline: first, document: nil)
        let before = try TermsReview(pending, on: h.board)
        #expect(before.receipts == nil)
        _ = try money(.payment, first, 25000)
        let returnID = try money(.refund, first, 5000)
        #expect(throws: MoveInputError.reference) { try commit(h, pending, before) }
        #expect(try h.board.offers.count == 2)
        let review = try TermsReview(pending, on: h.board)
        let warning = try #require(review.receipts?.warning)
        #expect(warning.contains("2 earlier receipts would stay separate"))
        #expect(warning.contains("registration changed"))
        #expect(!warning.contains("Private note"))
        #expect(review.receipts?.included == nil)
        let valid = MoveAction.offer(terms("HG-00026"), kind: .agreed, baseline: first, document: nil)
        let carrying = try TermsReview(valid, on: h.board)
        #expect(carrying.receipts?.warning == nil)
        #expect(carrying.receipts?.included?.contains("$200.00 net") == true)
        _ = try money(.payment, other, 3456)
        _ = try money(.payment, nil, 4500)
        _ = try money(.extraRequested, first, 240000)
        try review.verify(pending, on: h.board)
        try carrying.verify(valid, on: h.board)
        try h.act(.delete(returnID))
        _ = try money(.refund, first, 5000)
        #expect(throws: MoveInputError.reference) { try commit(h, pending, review) }
        #expect(throws: MoveInputError.reference) { try commit(h, valid, carrying) }
        try commit(h, pending, TermsReview(pending, on: h.board))
        let board = try h.board
        let target = try #require(board.offers.last)
        #expect(target.value.baselineId == first && board.offers.count == 3)
        #expect(board.selected?.id == first)
        #expect(ReceiptSummary(board, for: target.id).held == 2)
        #expect(MoveBalance(board).linkedPaidCents == 20000)
        let next = MoveAction.offer(terms("HG-00027"), kind: .agreed, baseline: target.id, document: nil)
        let further = try TermsReview(next, on: board)
        #expect(further.receipts?.warning == warning)
    }
}
