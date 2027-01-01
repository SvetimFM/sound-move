import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct BidTrioTests {
    private typealias Desk = BidPairTests.Desk
    private typealias Position = BidTrio.Position

    private struct Cases: Decodable {
        struct Start: Decodable {
            let groups: String
            let outside: [Int]
            let plan: Int
            let pair: [Int]
            let want: [Int]
        }
        struct Load: Decodable {
            let lines: [[Int?]]
            let want: [Int]
        }
        struct Boxes: Decodable {
            let figures: [[Int?]]
            let caution: Bool
            let want: String
        }
        struct Prices: Decodable {
            let rows: [[Int?]]
            let shapes: [String]
            let flips: [String]
        }
        let opening: [Start]
        let coverage: [Load]
        let cartons: [Boxes]
        let costs: [Prices]

        static func examples() throws -> Self {
            try VectorFixtures.decode(Self.self, fromVector: "three-offers.json")
        }
    }

    @Test func theStartingOrderMatchesTheGuideAndPreservesThePair() throws {
        let tests = try Cases.examples().opening
        #expect(tests.count == 18)
        for test in tests {
            let group = Array(test.groups)
            let result = BidTrio.opening(
                Array(1...group.count), plan: test.plan > 0 ? test.plan : nil, pair: test.pair,
                common: { group[$0 - 1] == group[$1 - 1] }, eligible: { !test.outside.contains($0) })
            #expect(result == test.want)
        }
    }

    @Test func threeCountsPerLooseLineAndOneBoxPlan() throws {
        let tests = try Cases.examples()
        #expect(tests.coverage.count == 7 && tests.cartons.count == 10)
        for test in tests.coverage {
            let counts = BidTrio.Coverage(test.lines.map { ($0[0]!, Array($0.dropFirst())) })
            #expect([counts.same, counts.different, counts.unchecked] == test.want)
            #expect(counts.total == test.lines.count)
        }
        for test in tests.cartons {
            let decision = BidTrio.Cartons.check(test.figures.map { ($0[0], $0[1]) }, caution: test.caution)
            #expect(decision.rawValue == test.want)
        }
        let choices: [Int?] = [nil, 0, 1, 2, 3, 4, 5, 6, 7]
        var lines = [(Int, [Int?])]()
        for n in 1...6 {
            for a in choices {
                for b in choices {
                    for c in choices {
                        let answers = [a, b, c]
                        let differ = answers.contains { $0 != nil && $0 != n }
                        let match = answers.allSatisfy { $0 == n }
                        let result = BidTrio.Coverage([(n, answers)])
                        #expect(
                            result.different == (differ ? 1 : 0) && result.same == (match ? 1 : 0) && result.total == 1)
                        lines.append((n, answers))
                    }
                }
            }
        }
        let all = BidTrio.Coverage(lines)
        #expect(all.total == 4374 && all.same == 6 && all.different == 4326 && all.unchecked == 42)
    }

    @Test func everyOrderingGivesTheSameStrictReversals() throws {
        let tests = try Cases.examples().costs
        #expect(tests.count == 10)
        let slots: [(Position, Position)] = [(.a, .b), (.a, .c), (.b, .c)]
        let orders = [[0, 1, 2], [0, 2, 1], [1, 2, 0], [1, 0, 2], [2, 0, 1], [2, 1, 0]]
        for test in tests {
            let prices = test.rows.map { row in
                BidPrice(base: row[0], charges: row.count == 3 ? [(row[1]!, row[2]!)] : [])
            }
            for order in orders {
                let mapped = order.map { prices[$0] }
                let matches = slots.map { a, b in
                    BidTrio.Comparison(
                        first: a, second: b, pair: .init(UUID(), UUID()), common: nil,
                        difference: BidDifference(mapped[a.rawValue], mapped[b.rawValue]))
                }
                if order == orders[0] {
                    #expect(matches.map(\.id) == ["AB", "AC", "BC"])
                    #expect(matches.map { $0.difference.shape.rawValue } == test.shapes)
                    #expect(matches.compactMap(\.reversal) == test.flips)
                }
                let abc = Array("ABC")
                let original = matches.compactMap(\.reversal).map { letters in
                    String(letters.map { abc[order[abc.firstIndex(of: $0)!]] })
                }
                #expect(original.sorted() == test.flips.sorted())
                #expect(matches.compactMap(\.message).count == test.flips.count)
            }
        }
    }

    private func scenario() throws -> (Desk, Offer, Offer, Offer, Offer) {
        let (prepared, a, b, _) = try BidPairTests.rehearsal(secondYear: 2028)
        var desk = prepared
        let c = try desk.addOffer(
            "Fictional Maple", 402000, role: .broker,
            actual: "Fictional Ferry LLC", identifier: "MC 12002", year: 2028)
        let revision = try desk.addOffer(
            "Fictional Juniper", 547500, role: .broker,
            actual: "Fictional Bay", identifier: "MC 10201", kind: .proposed, earlier: b.id)
        let date = CalendarDate(year: 2027, month: 3, day: 12)
        try desk.add(.book(.elevatorDestination, "Private booking 206-555-0103", date, date.shifted(2)))
        return (desk, a, b, c, revision)
    }

    @Test func verifyWhoWillArriveThenReconcileASeattleMove() throws {
        let (initial, a, b, c, _) = try scenario()
        var desk = initial
        let board = desk.board
        let selection = try #require(BidTrio.start(board))
        #expect(selection.ids == [a.id, b.id, c.id])
        let review = try #require(BidTrio(board, selection, now: Date()))
        #expect(review.summary == "Showing 3 of 4. Offer #1 stays in your plan.")
        #expect(review.applicable == 2)
        #expect(review.versions.map(\.label) == ["A · #1", "B · #2", "C · #3"])
        #expect(review.versions.map(\.selected) == [true, false, false])
        #expect(review.versions.map(\.subtotal) == ["$4,850.00", "$4,930.00–$5,380.00", "$4,020.00"])
        #expect(review.versions.map(\.checkAccess) == [false, true, true])
        #expect(review.accessConcern?.contains("B, C") == true)
        #expect(review.versions[1].checks.count == 2)
        #expect(review.versions.map(\.deposit).prefix(2) == ["$0.00", "$900.00"])
        #expect(review.versions[1].boxes == "30 quoted · 50 planned")
        #expect(review.versions[1].carrier?.contains("Fictional Ferry") == true)
        #expect(review.versions[1].missing.joined().contains("1 excluded"))
        #expect(review.versions[1].additions.contains("$650.00–$1,100.00"))
        #expect(review.versions[2].missing.joined().contains("2 unpriced"))
        #expect(review.services.count == 2 && review.services.contains { $0.values[1] == "Excluded" })
        #expect(review.cartons == .differentPlans)
        #expect(review.coverage.total == 4 && review.coverage.different == 3 && review.coverage.unchecked == 1)
        #expect(review.comparisons.map(\.common) == [nil, nil, .carrier])
        #expect(review.comparisons.compactMap(\.reversal) == ["BA"])
        #expect(
            review.comparisons[0].message
                == "B quotes $570.00 less than A. With the listed extras, B’s subtotal is $80.00–$530.00 higher.")
        let finding = try #require(review.notices.first)
        #expect(review.notices.count == 1 && finding.positions == [.b])
        #expect(finding.alert.subject == .carrier && finding.alert.offerID == b.id && finding.alert.priority == 0)
        #expect(finding.alert.evidence(in: board, now: Date())?.offer.id == b.id)
        let exposed = String(reflecting: review).lowercased()
        for word in ["private", "do not copy", "206-555-0103", "whistling"] { #expect(!exposed.contains(word)) }

        for match in review.comparisons {
            let pair = try #require(BidPair(board, match.pair, now: Date()))
            let display = try #require(selection.display(match, on: board))
            #expect(display.selection == match.pair && display.current(board))
            let reversed = try #require(display.swapped(on: board))
            #expect(reversed.selection == match.pair.swapped)
            #expect(reversed.addingThird(on: board)?.ids.starts(with: [pair.b.id, pair.a.id]) == true)
            #expect(pair.a.id == selection.ids[match.first.rawValue])
            #expect(pair.b.id == selection.ids[match.second.rawValue])
            #expect(pair.difference == match.difference)
            if match.id == "AC" {
                #expect(selection.explanation(for: pair) == "Offer #3 is B here and C in the three-offer review.")
                #expect(!pair.a.draft.contains("4,020") && !pair.b.draft.contains("4,850"))
            }
            if match.id == "AB" { #expect(selection.explanation(for: pair) == nil) }
        }
        #expect(board.entries.count == desk.board.entries.count && desk.board.selected?.id == a.id)
        var less = RequirementsDraft(board)
        less.selected = [.assembly]
        try desk.add(.requirements(less))
        let reduced = try #require(BidTrio(desk.board, selection, now: Date()))
        #expect(reduced.versions[1].subtotal == "$4,280.00")
        #expect(reduced.comparisons.compactMap(\.reversal).isEmpty)
        #expect(reduced.services.last?.title.contains("Outside") == true)
        #expect(reduced.services.last?.values[1].lowercased().contains("shuttle") == true)
    }

    @Test func aChangedCarrierKeepsTheOriginalDenialAndRelatedEvidenceOnlyOnce() throws {
        let (initial, a, b, c, proposal) = try scenario()
        var desk = initial
        let board = desk.board
        let start = try #require(BidTrio.start(board))
        let next = try #require(start.alternatives(.b, on: board).first { $0.id == proposal.id })
        let change = try #require(start.replacing(.b, with: next, on: board))
        #expect(change.ids == [a.id, proposal.id, c.id])
        let changed = try #require(BidTrio(board, change, now: Date()))
        #expect(changed.notices.count == 1 && changed.versions[1].watch.joined().contains("proposed"))
        let alert = try #require(changed.notices.first?.alert)
        #expect(alert.earlier && alert.contextID == proposal.id && alert.offerID == b.id)
        #expect(alert.evidence(in: board, now: Date())?.record?.value.subject == .carrier)
        let two = try #require(start.replacing(.c, with: next, on: board))
        let both = try #require(BidTrio(board, two, now: Date()))
        #expect(both.notices.map(\.positions) == [[.b, .c]])
        let other = try desk.addOffer("Fictional Coast")
        let unrelated = try desk.addOffer("Fictional Sound")
        try desk.add(.check(unrelated.id, .discrepancy, name: nil, number: nil))
        let current = desk.board
        #expect(start.current(current))
        #expect(BidTrio.start(current)?.ids == [a.id, b.id, other.id])
        let row = try #require(start.alternatives(.b, on: current).first { $0.id == other.id })
        let three = try #require(start.replacing(.b, with: row, on: current))
        let linked = try #require(BidTrio(current, three, now: Date()))
        #expect(linked.notices.count == 1 && linked.notices.first?.positions.isEmpty == true)
        #expect(linked.notices.first?.alert.offerID == b.id)
        let outside = try desk.compare(a, other)
        #expect(start.explanation(for: outside)?.contains("outside") == true)
        let inquiry = CompanyInquiry(authority: .carrierActive, phone: .same, callback: .confirmed)
        #expect(throws: MoveInputError.registration) {
            try desk.add(
                .check(
                    b.id, .matched, name: "Fictional Ferry", number: "USDOT 15555", subject: .carrier, inquiry: inquiry)
            )
        }
        try desk.add(
            .check(
                b.id, .matched, name: "Fictional Ferry", number: "USDOT 15555", subject: .carrier, inquiry: inquiry,
                carrierPaper: "US DOT #15555"))
        #expect(alert.evidence(in: desk.board, now: Date()) != nil)
        let currentCheck = InquirySnapshot(board: desk.board, id: b.id, subject: .carrier)
        try desk.add(
            .check(
                b.id, .matched, name: "Fictional Ferry", number: "USDOT 15555", subject: .carrier,
                inquiry: inquiry, snapshot: currentCheck, resolve: true, carrierPaper: "US DOT #15555"))
        #expect(alert.evidence(in: desk.board, now: Date()) == nil)
    }

    @Test func warningFlagsSurviveMissingPricesAndNeverChangeACredit() throws {
        var desk = Desk()
        let a = try desk.addOffer("Fictional Pear", identifier: "USDOT 17770", kind: .agreed)
        let b = try desk.addOffer("Fictional Birch", 428000, deposit: 550000, cash: true, blanks: true)
        let c = try desk.addOffer("Fictional Coast", 0, role: .unknown)
        try desk.add(desk.board.selection(a))
        try desk.add(.money(.payment, .init(amountCents: 25000, currency: "USD"), reason: "My private receipt"))
        let now = Date()
        let board = desk.board
        let start = try #require(BidTrio.start(board, addingTo: .init(a.id, b.id)))
        #expect(start.ids == [a.id, b.id, c.id])
        let review = try #require(BidTrio(board, start, now: now))
        #expect(review.applicable == 1)
        let flags = review.versions[1].watch.joined()
        for phrase in ["cash-only", "blank fields", "deposit exceeds"] { #expect(flags.contains(phrase)) }
        #expect(review.versions[2].price.base == 0 && review.versions[2].price.subtotal == nil)
        #expect(review.versions[2].quote == "$0.00" && review.versions[2].carrier == "Carrier not named")
        #expect(review.comparisons[2].difference.shape == .unknown)
        let missing = try desk.addOffer("Fictional Paper", nil)
        let change = try desk.addOffer(
            "Fictional Pear", 450000, identifier: "USDOT 17779", kind: .proposed, earlier: a.id)
        let current = desk.board
        let m = try #require(start.alternatives(.b, on: current).first { $0.id == missing.id })
        let q = try #require(start.alternatives(.c, on: current).first { $0.id == change.id })
        let both = try #require(start.replacing(.b, with: m, on: current)?.replacing(.c, with: q, on: current))
        let page = try #require(BidTrio(current, both, now: now))
        #expect(page.versions[1].price.base == nil && page.versions[1].subtotal == "Base price missing")
        #expect(page.versions[0].subtotal == "$4,850.00" && page.versions[2].subtotal == "$4,500.00")
        let warning = try #require(ReceiptSummary(current, for: change.id).warning)
        #expect(warning.contains("registration changed") && page.versions[2].watch.contains(warning))
        #expect(!String(reflecting: page).contains("My private receipt"))
        #expect(current.selected?.id == a.id && MoveBalance(current).paidCents == 25000)
    }

    @Test func noHiddenReplacementOnSyncOrAnotherHousehold() throws {
        var desk = Desk()
        #expect(BidTrio.start(desk.board) == nil)
        let early = try desk.addOffer("Same Mover")
        let a = try desk.addOffer("Same Mover")
        #expect(BidTrio.start(desk.board) == nil)
        let b = try desk.addOffer("Same Mover")
        let c = try desk.addOffer("Same Mover")
        let board = desk.board
        #expect(BidTrio.start(board, addingTo: .init(a.id, a.id)) == nil)
        #expect(BidTrio.start(board, addingTo: .init(a.id, UUID())) == nil)
        let start = try #require(BidTrio.start(board, addingTo: .init(a.id, b.id)))
        let row = try #require(start.alternatives(.c, on: board).first { $0.id == c.id })
        let last = try #require(start.replacing(.c, with: row, on: board))
        #expect(last.ids == [a.id, b.id, c.id])
        let active = try #require(BidPair.Display(board, .init(a.id, b.id)))
        #expect(active.addingThird(on: board) == start)
        #expect(active.replacing(a.id, with: row, on: board)?.selection == BidPair.Selection(c.id, b.id))
        #expect(active.replacing(a.id, with: active.b, on: board) == nil)
        #expect(active.replacing(c.id, with: row, on: board) == nil)
        #expect(BidPair.Display(board, .init(a.id, a.id)) == nil)
        let match = try #require(BidTrio(board, start, now: Date())?.comparisons.last)
        #expect(last.display(match, on: board) == nil)
        let raw = try JSONEncoder().encode(desk.events)
        let source = String(decoding: raw, as: UTF8.self)
        let move = board.move
        for household in [true, false] {
            let id = UUID()
            let from = household ? move.householdId : move.id
            let alternate = MoveProjection(
                id: household ? move.id : id, householdId: household ? id : move.householdId,
                originHomeId: move.originHomeId, destinationHomeId: move.destinationHomeId, dateWindow: nil,
                captureIntent: nil)
            let updates = source.replacingOccurrences(
                of: from.uuidString, with: id.uuidString, options: .caseInsensitive)
            let other = MoveBoard(
                move: alternate, homes: [],
                events: try JSONDecoder().decode([EventEnvelope].self, from: Data(updates.utf8)))
            #expect(other.offers.map(\.id) == board.offers.map(\.id))
            #expect(!last.current(other) && last.alternatives(.c, on: other).isEmpty)
            #expect(BidTrio(other, last, now: Date()) == nil)
            #expect(last.replacing(.c, with: row, on: other) == nil)
            let foreign = try #require(OfferIndex(other).rows.first { $0.id == early.id })
            #expect(last.replacing(.a, with: foreign, on: board) == nil)
        }
        try desk.add(.delete(early.id))
        let changed = desk.board
        #expect(!active.current(changed) && active.addingThird(on: changed) == nil)
        #expect(active.swapped(on: changed) == nil && active.replacing(a.id, with: row, on: changed) == nil)
        #expect(!start.current(changed) && !last.current(changed))
        #expect(last.replacing(.c, with: row, on: changed) == nil && row.offer(on: changed) == nil)
        let reset = try #require(BidTrio.start(changed))
        #expect(reset.ids == last.ids && reset.rows.map(\.number) == [1, 2, 3])
        let page = try #require(BidTrio(changed, reset, now: Date()))
        #expect(page.summary.contains("No offer selected"))
        #expect(page.applicable == 1 && page.coverage.total == 0)
        try desk.add(.delete(c.id))
        #expect(BidTrio.start(desk.board) == nil && !reset.current(desk.board))
    }

    @Test func anyThreeOfFortyAndNoDuplicate() throws {
        var desk = Desk()
        for _ in 1...40 { _ = try desk.addOffer("Fictional Rain") }
        let second = desk.board.offers[1]
        try desk.add(desk.board.selection(second))
        let board = desk.board
        let start = try #require(BidTrio.start(board))
        #expect(start.rows.map(\.number) == [2, 1, 3])
        let all = OfferIndex(board).rows
        for slot in Position.allCases {
            let options = start.alternatives(slot, on: board)
            #expect(options.count == 38)
            #expect(options.map(\.number) == options.map(\.number).sorted())
            for candidate in all {
                var requested = start.ids
                requested[slot.rawValue] = candidate.id
                let valid = Set(requested).count == 3
                let changed = start.replacing(slot, with: candidate, on: board)
                #expect(changed?.ids == (valid ? requested : nil))
                #expect(options.contains(candidate) == valid)
            }
        }
        let last = try #require(BidTrio.start(board, addingTo: .init(board.offers[38].id, second.id)))
        #expect(last.rows.map(\.number) == [39, 2, 1])
        #expect(BidTrio(board, last, now: Date())?.applicable == 1)
        #expect(desk.board.entries.count == board.entries.count && desk.board.selected?.id == second.id)
    }
}
