import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct OfferIndexTests {
    private struct Examples: Decodable {
        struct Record: Decodable {
            let vendor: String
            let carrier: String?
            let identifier: String?
        }
        struct Search: Decodable {
            let text: String
            let positions: [Int]
        }
        let offers: [Record]
        let selected: Int
        let queries: [Search]
    }

    @Test func fortyFiveSearchesFindOnlyDisplayedBusinessDetails() throws {
        let sample = try VectorFixtures.decode(Examples.self, fromVector: "offer-search.json")
        #expect(sample.queries.count == 45)
        let move = MoveProjection(
            id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: nil,
            captureIntent: .quickEstimate)
        let phone = UUID()
        let clock = HLCGenerator()
        var events = [EventEnvelope]()
        func read() -> MoveBoard { MoveBoard(move: move, homes: [], events: events.reversed()) }
        func save(_ action: MoveAction) throws {
            let context = CommandContext(deviceId: phone, hlcGenerator: clock)
            let row = try read().record(action, context: context)
            events.append(row)
        }
        #expect(OfferIndex(read()).rows.isEmpty)
        for row in sample.offers {
            let terms = MoveTerms(
                vendor: row.vendor, role: row.carrier == nil ? .carrier : .broker, carrier: row.carrier,
                identifier: row.identifier, quoteType: .binding, total: .init(amountCents: 95000, currency: "USD"),
                deposit: nil, pickup: nil, delivery: nil, valuation: .unknown, cancellationOn: nil,
                terms: "Private note", written: true, surveyed: true, cashOnly: false, blankFields: false)
            try save(.offer(terms, kind: .agreed, baseline: nil, document: nil))
        }
        #expect(OfferIndex(read()).rows.first?.number == 12)
        let chosen = read().offers[sample.selected - 1]
        try save(.plan(.professional, .shared, .cost, offer: chosen.id))
        try save(.money(.payment, .init(amountCents: 25000, currency: "USD"), reason: "My private receipt"))
        let board = read()
        let index = OfferIndex(board)
        #expect(index.rows.first?.number == sample.selected)
        #expect(index.rows.filter(\.selected).count == 1)
        #expect(index.matches(" ").count == 12)
        #expect(index.matches("private receipt").isEmpty)
        for search in sample.queries {
            let matches = index.matches(search.text)
            #expect(matches.map(\.number) == search.positions, "\(search.text.debugDescription)")
        }
        for row in index.rows {
            #expect(row.offer(on: board)?.id == row.id)
            #expect(row.reference == board.reference(for: row.id))
        }
        let last = try #require(index.matches("#12").first)
        try save(.delete(board.offers[0].id))
        let renumbered = read()
        #expect(last.offer(on: renumbered) == nil)
        #expect(OfferIndex(renumbered).matches("#11").first?.id == last.id)
        #expect(renumbered.selected?.id == chosen.id)
        #expect(MoveBalance(renumbered).paidCents == 25000)
    }
}
