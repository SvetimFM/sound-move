import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct BidFamilyTests {
    struct Profile: Decodable {
        let name: String
        let trade: String?
        let usdot: String?
        let ids: [Int]
    }
    struct Entry: Decodable {
        let name: String
        let role: String?
        let carrier: String?
        let number: String?
        let parent: Int?
        let kind: String?
        let missing: Bool?
        let zero: Bool?
        let written: Bool?
        let blanks: Bool?
        let cashOnly: Bool?
    }
    struct Link: Decodable {
        let a: Int
        let b: Int
        let link: String?
    }
    struct Example: Decodable {
        let caseName: String
        let entries: [Entry]
        let leads: [Profile]
        let groups: [[Int]]
        let outside: [String: String]
        let links: [Link]
    }

    @Test func commonTradingNamesVersionsRoleAndTotalsAreIndependentOfEntryOrder() throws {
        let examples = try VectorFixtures.decode([Example].self, fromVector: "bid-families.json")
        #expect(examples.count == 26)
        for sample in examples {
            let household = UUID()
            let move = UUID()
            let context = CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
            let (actor, human) = EventEnvelopeBuilder.userActionProvenance(context: context)
            let ids = sample.entries.map { _ in UUID() }
            let offers = try sample.entries.enumerated().map { index, row -> Offer in
                let money = Money(amountCents: row.zero == true ? 0 : 485000, currency: "USD")
                let terms = MoveTerms(
                    vendor: row.name, role: .init(rawValue: row.role ?? "carrier"), carrier: row.carrier,
                    identifier: row.number, quoteType: .binding, total: row.missing == true ? nil : money, deposit: nil,
                    pickup: nil,
                    delivery: nil, valuation: .fullValue, cancellationOn: nil, terms: nil, written: row.written ?? true,
                    surveyed: true, cashOnly: row.cashOnly ?? false, blankFields: row.blanks ?? false)
                let baseline = row.parent.map { ids.indices.contains($0) ? ids[$0] : UUID() }
                let core = MoveOfferRecorded(
                    type: "move.offer_recorded", moveId: move,
                    kind: .init(rawValue: row.kind ?? "estimate"), baselineId: baseline, documentId: nil, terms: terms)
                let event = try EventEnvelopeBuilder.makeEnvelope(
                    index: index, householdId: household, streamType: .moveEntry,
                    streamId: ids[index], event: .moveOfferRecorded(core), actor: actor, provenance: human,
                    proposalId: nil, context: context)
                return Offer(event, core)
            }
            let nodes = sample.leads.map { row in
                let p = MoverProfile(
                    name: row.name, tradeName: row.trade, role: .carrier, origin: .referral, utcId: nil, permit: nil,
                    usdot: row.usdot, mc: nil)
                return p.overlapKeys.union(row.ids.map { BidComparison.offerKey(ids[$0]) })
            }
            let expected = Set(sample.groups.map { group in Set(group.map { ids[$0] }) })
            let counts = sample.entries.count - sample.outside.count - sample.groups.count
            for bids in [
                BidComparison(offers: offers, profiles: nodes),
                BidComparison(offers: offers.reversed(), profiles: nodes.reversed()),
            ] {
                #expect(Set(bids.groups) == expected, "\(sample.caseName)")
                #expect(bids.uncounted == sample.outside.count && bids.repeated == counts, "\(sample.caseName)")
                for i in ids.indices {
                    #expect(bids.omission(ids[i])?.rawValue == sample.outside[String(i)], "\(sample.caseName) · \(i)")
                    #expect(bids.common(ids[i], ids[i]) == nil && bids.common(UUID(), ids[i]) == nil)
                }
                for pair in sample.links {
                    #expect(bids.common(ids[pair.a], ids[pair.b])?.rawValue == pair.link, "\(sample.caseName)")
                    #expect(bids.common(ids[pair.b], ids[pair.a])?.rawValue == pair.link, "\(sample.caseName)")
                }
            }
        }
    }
}
