import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct BidPairTests {
    struct Desk {
        let device = UUID()
        let generator = HLCGenerator()
        let trip = MoveProjection(
            id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: nil,
            captureIntent: nil)
        var events = [EventEnvelope]()
        var items = [ItemProjection]()
        var state = "OR"
        var board: MoveBoard {
            let homes = [(trip.originHomeId, "WA"), (trip.destinationHomeId, state)].map {
                HomeProjection(
                    id: $0.0, householdId: trip.householdId,
                    address: Address(
                        line1: "123 Private Way", line2: nil, city: "", region: $0.1, postalCode: "", country: "US",
                        latitude: nil, longitude: nil), kind: nil)
            }
            return MoveBoard(move: trip, homes: homes, items: items, events: events.reversed())
        }
        mutating func item(_ label: String, _ qty: Int = 1) -> UUID {
            let shape = InventoryLine(label, quantity: qty)
            let id = UUID()
            items.append(
                .init(
                    id: id, householdId: trip.householdId, homeId: trip.originHomeId,
                    roomId: UUID(), label: label, category: .furniture, quantity: qty, quantityIsEstimate: false,
                    volumeRange: shape.volume, weightRange: shape.weight, dimensionRange: nil, fragile: false,
                    disassemblyNotes: nil, disposition: .move))
            return id
        }
        mutating func add(_ action: MoveAction) throws {
            let next = try board.record(action, context: .init(deviceId: device, hlcGenerator: generator))
            events.append(next)
        }
        mutating func addOffer(
            _ name: String, _ cost: Int? = 485000, role: VendorRole = .carrier, actual: String? = nil,
            identifier: String? = nil, deposit: Int? = nil, year: Int = 2027,
            kind: MoveOfferRecordedKind = .estimate, earlier: UUID? = nil, notes: String? = "Do not copy",
            cash: Bool = false, blanks: Bool = false
        ) throws -> Offer {
            let delivery = DateWindow(
                earliestOn: .init(year: year, month: 3, day: 12), latestOn: .init(year: year, month: 3, day: 14),
                flexibility: .unknown)
            let t = MoveTerms(
                vendor: name, role: role, carrier: actual, identifier: identifier,
                quoteType: .binding, total: cost.map { .init(amountCents: $0, currency: "USD") },
                deposit: deposit.map { .init(amountCents: $0, currency: "USD") }, pickup: nil, delivery: delivery,
                valuation: .fullValue,
                cancellationOn: nil, terms: notes, written: true, surveyed: true, cashOnly: cash, blankFields: blanks)
            try add(.offer(t, kind: kind, baseline: earlier, document: nil))
            return try #require(board.offers.last)
        }
        func compare(_ a: Offer, _ b: Offer) throws -> BidPair {
            try #require(BidPair(board, .init(a.id, b.id), now: Date()))
        }
    }

    static func rehearsal(secondYear: Int = 2027) throws -> (Desk, Offer, Offer, UUID) {
        var c = Desk()
        let chair = c.item("Whistling private chair", 5)
        let piano = c.item("My private piano")
        let table = c.item("My private table")
        _ = c.item("My private lamp")
        let a = try c.addOffer("Fictional Cedar", identifier: "USDOT 11000", deposit: 0)
        let b = try c.addOffer(
            "Fictional Juniper", 428000, role: .broker, actual: "Fictional Ferry", identifier: "MC 10201",
            deposit: 90000, year: secondYear)
        try c.add(c.board.selection(a))
        try c.add(
            .check(
                b.id, .matched, name: "Fictional Juniper", number: "MC 10201",
                inquiry: .init(authority: .brokerActive, phone: .same, callback: .confirmed)))
        try c.add(
            .check(
                b.id, .discrepancy, name: "Fictional Ferry", number: "USDOT 15555", subject: .carrier,
                inquiry: .init(authority: .carrierActive, phone: .same, callback: .denied)))
        var needs = RequirementsDraft(c.board)
        needs.selected = [.shuttle, .assembly]
        try c.add(.requirements(needs))
        var first = OfferScopeDraft(c.board, offer: a)
        first.markUncheckedLinesListed()
        for i in first.answers.indices { first.answers[i].treatment = .included }
        first.basis = .manual
        first.planned = "40"
        first.quotedBoxes = "40"
        try c.add(.scope(first))
        var offered = OfferScopeDraft(c.board, offer: b)
        offered.counts = [chair: "3", piano: "0", table: "2"]
        offered.basis = .manual
        offered.planned = "50"
        offered.quotedBoxes = "30"
        for i in offered.answers.indices {
            if offered.answers[i].id == .shuttle {
                offered.answers[i].treatment = .extra
                offered.answers[i].low = "650"
                offered.answers[i].high = "1100"
            } else {
                offered.answers[i].treatment = .excluded
            }
        }
        try c.add(.scope(offered))
        return (c, a, b, piano)
    }

    @Test func aCarrierDisputeComesBeforeAReversalAndNoQuestionUsesAnotherVersion() throws {
        let (prepared, a, b, piano) = try Self.rehearsal()
        var c = prepared
        let current = c.board
        let count = current.entries.count
        let review = try c.compare(a, b)
        #expect(BidPair.start(current) == review.selection)
        #expect(review.next.count == 3 && review.disputed)
        #expect(review.next.first?.source == b.id)
        #expect(review.next.first?.detail.contains("Fictional Ferry") == true)
        #expect(review.next.first?.detail.contains("payee") == true)
        #expect(review.b.handoff.parties.count == 2 && review.b.handoff.parties[0].gaps.isEmpty)
        #expect(
            review.difference.reverses && review.difference.quoted == -57000 && review.difference.known == 8000...53000)
        #expect(review.b.price.subtotal == 493000...538000)
        #expect(review.b.price.additionsLabel == "$650.00–$1,100.00")
        #expect(review.b.counts == "0 of 4 match · 1 omitted · 1 short · 1 above list · 1 unchecked")
        #expect(review.lines.count == 4 && review.b.serviceStatus.contains("1 excluded"))
        #expect(review.lines.first { $0.id == piano }?.b == 0)
        #expect(review.lines.contains { $0.b == nil })
        #expect(review.a.boxes != review.b.boxes && review.b.boxes == "30 quoted · 50 planned")
        for side in [review.a, review.b] {
            #expect((1...3).contains(side.questions.count))
            for secret in [
                "private", "Fictional", "Do not copy", "did not confirm", "USDOT", "MC 10201",
                side.id == a.id ? "4,280" : "4,850",
            ] {
                #expect(!side.draft.lowercased().contains(secret.lowercased()))
            }
        }
        #expect(review.b.draft.contains("$4,280.00"))
        let swapped = try #require(BidPair(current, review.selection.swapped, now: Date()))
        #expect(swapped.difference.known == -53000 ... -8000)
        #expect(swapped.a.draft == review.b.draft && swapped.b.draft == review.a.draft)
        #expect(c.board.selected?.id == a.id && c.board.entries.count == count)
        let preview = try #require(BidPreview(current, selection: review.selection, id: b.id, now: Date()))
        #expect(preview.current(current, selection: review.selection, now: Date()))
        #expect(!preview.current(current, selection: review.selection.swapped, now: Date()))
        var revised = RequirementsDraft(c.board)
        revised.selected = [.assembly]
        try c.add(.requirements(revised))
        let changed = try c.compare(a, b)
        #expect(changed.b.scope.outsideServices.map(\.service) == [.shuttle])
        #expect(changed.b.scope.findings.joined().contains("Outside your current"))
        #expect(changed.b.price.extras == nil && !changed.difference.reverses)
        #expect(!preview.current(c.board, selection: review.selection, now: Date()))
    }

    @Test func relatedRecordsPointToTheirOwnCallsEvenAcrossRevisionsAndNeverPromoteMatches() throws {
        var c = Desk()
        let original = try c.addOffer("Fictional Cedar", identifier: "USDOT 11000")
        let replacement = try c.addOffer("Fictional Ridge", kind: .proposed, earlier: original.id)
        let repeatName = try c.addOffer("Fictional Cedar LLC")
        let other = try c.addOffer("Fictional Lake")
        let noLink = try c.addOffer("Fictional Peak")
        try c.add(
            .check(
                original.id, .discrepancy, name: nil, number: nil,
                inquiry: .init(authority: .carrierActive, phone: .same, callback: .denied)))
        try c.add(.check(noLink.id, .discrepancy, name: nil, number: nil))
        let initial = try c.compare(replacement, other)
        #expect(initial.next.first?.label == "Earlier · #1" && initial.next.first?.source == original.id)
        #expect(initial.a.omission == .proposed && initial.common == nil)
        let linked = try c.compare(repeatName, other)
        #expect(linked.next.first?.label == "Possibly related · #1")
        #expect(linked.related.map(\.source) == [original.id])
        #expect(linked.a.handoff.concerns.isEmpty)
        #expect(!linked.a.questions.joined().contains("denied"))
        let same = try c.compare(original, repeatName)
        #expect(same.next.first?.label == "A · #1" && same.related.isEmpty)
        #expect(same.common == .company && BidPair.start(c.board)?.b == other.id)
        let match = CompanyInquiry(authority: .carrierActive, phone: .same, callback: .confirmed)
        try c.add(.check(original.id, .matched, name: "Fictional Cedar", number: "USDOT 11000", inquiry: match))
        #expect(try c.compare(repeatName, other).disputed)
        try c.add(
            .check(
                original.id, .matched, name: "Fictional Cedar", number: "USDOT 11000", inquiry: match,
                snapshot: .init(board: c.board, id: original.id, subject: .company), resolve: true))
        let closed = try c.compare(repeatName, other)
        #expect(!closed.disputed && !closed.a.handoff.gaps.isEmpty && closed.related.isEmpty)
        #expect(try c.compare(replacement, other).related.isEmpty)
        #expect(BidPair(c.board, .init(other.id, other.id), now: Date()) == nil)
        #expect(BidPair(c.board, .init(UUID(), original.id), now: Date()) == nil)
        let old = try #require(BidPreview(c.board, selection: closed.selection, id: other.id, now: Date()))
        _ = c.item("Changed quantity", 7)
        #expect(!old.current(c.board, selection: closed.selection, now: Date()))
        try c.add(.delete(repeatName.id))
        #expect(BidPair(c.board, closed.selection, now: Date()) == nil)
    }

    @Test func sameNamesAndMissingValuesKeepYearWindowAndPaymentVisible() throws {
        var c = Desk()
        let a = try c.addOffer("Fictional Rain", deposit: 0, notes: nil)
        let b = try c.addOffer(
            "Fictional Rain", actual: "Not named", identifier: "Not stated", deposit: 590000,
            year: 2028, notes: "Not stated", cash: true, blanks: true)
        let date = CalendarDate(year: 2027, month: 3, day: 12)
        try c.add(.book(.elevatorDestination, "Elevator", date, date.shifted(2)))
        let result = try c.compare(a, b)
        #expect(result.a.access.isEmpty && !result.b.access.isEmpty)
        #expect(result.next.first?.kind == .payment && result.next.first?.source == b.id)
        let differences = Dictionary(uniqueKeysWithValues: result.changes.map { ($0.field, $0) })
        #expect(differences["Delivery"]?.after.contains("2028") == true)
        #expect(differences["Carrier"]?.before == "No entry" && differences["Carrier"]?.after == "“Not named”")
        #expect(differences["Other terms"]?.after == "“Not stated”")
        #expect(differences["Deposit"]?.before == "$0.00")
        #expect(result.b.handoff.gaps.joined().contains("two different carriers"))
        let questions = OfferReview(board: c.board, offer: b, now: Date()).findings.joined()
        #expect(questions.contains("deposit exceeds") && questions.contains("cancellation deadline"))
        #expect(result.b.omission == .blanks && result.providers.groups.count == 1)
        #expect(result.b.prompts.map(\.kind).contains(.document))
        #expect(result.b.prompts.map(\.kind).contains(.identity))
    }

    @Test func currentSelectionAndHeavyVersionsRemainDistinct() throws {
        var c = Desk()
        #expect(BidPair.start(c.board) == nil)
        let first = try c.addOffer("Fictional Lake", identifier: "USDOT 14001")
        let peer = try c.addOffer("Fictional Creek", identifier: "USDOT 14002")
        var end = first
        for i in 2..<40 {
            end = try c.addOffer("Fictional Lake", kind: i % 2 == 1 ? .agreed : .proposed, earlier: end.id)
        }
        try c.add(c.board.selection(end))
        for i in 1...247 { _ = c.item("Line \(i)", 2) }
        let board = c.board
        let choice = try #require(BidPair.start(board))
        #expect(choice == BidPair.Selection(end.id, peer.id))
        let result = try c.compare(end, peer)
        #expect(result.a.number == 40 && result.a.scope.unchecked == 247)
        #expect(result.providers.groups.count == 2 && result.providers.uncounted == 19)
        #expect(try c.compare(first, end).common == .revision)
        let preview = try #require(BidPreview(board, selection: choice, id: peer.id, now: Date()))
        try c.add(.check(first.id, .discrepancy, name: nil, number: nil))
        #expect(!preview.current(c.board, selection: choice, now: Date()))
        #expect(try c.compare(end, peer).next.first?.source == first.id)
    }
}
