import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct OfferListReviewTests {
    struct Piece: Decodable {
        let id: String
        let label: String
        let room: String
        let expected: Int
        let filled: String
        var target: OfferListTarget { .init(id: id, label: label, room: room, expected: expected, filled: filled) }
    }
    struct Example: Decodable {
        let text: String
        let error: String?
        let links: [String: String]?
        let unused: [String: String]?
        struct Action: Decodable {
            let line: Int?
            let to: String?
            let omit: String?
        }
        let actions: [Action]?
        let final: [String: Int]?
    }
    struct Fixture: Decodable {
        let home: [Piece]
        let tests: [Example]
    }
    func read(_ text: String, _ targets: [OfferListTarget]) throws -> OfferListReview {
        try OfferListReview(rows: OfferRows.parse(text), targets: targets)
    }
    @Test func bothClientsAgreeOnRowsConflictsOmissionsAndChosenCounts() throws {
        let fixture = try VectorFixtures.decode(Fixture.self, fromVector: "offer-rows.json")
        let home = fixture.home.map(\.target)
        #expect(fixture.tests.count >= 88)
        for (n, sample) in fixture.tests.enumerated() {
            if let code = sample.error {
                do {
                    _ = try read(sample.text, home)
                    Issue.record("Accepted invalid example \(n)")
                } catch let error as OfferRowError { #expect(error.problem.rawValue == code, "Example \(n)") }
                continue
            }
            var d = try read(sample.text, home)
            let paired = Dictionary(uniqueKeysWithValues: d.links.map { (String($0.key), $0.value) })
            let unused = Dictionary(uniqueKeysWithValues: d.summary.unused.map { (String($0.id), $0.reason.rawValue) })
            #expect(paired == sample.links, "Pairing \(n)")
            #expect(unused == sample.unused, "Unresolved \(n)")
            #expect(unused.count + paired.count == d.rows.count)
            for edit in sample.actions ?? [] {
                d.approved = true
                d.combined = true
                if let id = edit.omit { try d.omit(id) } else { try d.connect(try #require(edit.line), to: edit.to) }
                #expect(!d.approved && !d.combined)
            }
            if let expected = sample.final, !expected.isEmpty {
                if d.summary.cartonLines > 1 {
                    #expect(throws: OfferRowError(.combined)) { try d.checkedChanges() }
                    d.combined = true
                }
                #expect(throws: OfferRowError(.consent)) { try d.checkedChanges() }
                d.approved = true
                let updates = try d.checkedChanges()
                #expect(
                    Dictionary(uniqueKeysWithValues: updates.map { ($0.id, $0.quantity) }) == expected,
                    "Selected counts \(n)")
            }
        }
    }

    @Test func aQualificationCanWrapEvenAcrossPagesWithoutChangingItsOwnLineNumber() throws {
        let pages = ["1 x Desk\n\n2 x Lamps", "Not included on page 2\n1 × Sectional\nInventory:\n18 boxes"]
        let rows = try OfferRows.pdf(.init(text: SpanNormalization.joinPages(pages), pageCount: pages.count))
        #expect(rows.map(\.page) == [1,1,2,2])
        #expect(rows.map(\.line) == [1,3,2,4])
        #expect(rows.map(\.issue) == [nil,.hold,.hold,nil])
        #expect(rows.map(\.count) == [1,nil,nil,18])
        let separated = ["1 x Desk\nContact our office tomorrow.\nExcluded"]
        let clear = try OfferRows.pdf(.init(text: SpanNormalization.joinPages(separated), pageCount: 1))
        #expect(clear.count == 1 && clear[0].count == 1)
    }

    @Test func everyLineHasOnlyOneUseAndAnswersAreProtected() throws {
        let home = try VectorFixtures.decode(Fixture.self, fromVector: "offer-rows.json").home.map(\.target)
        var d = try read("1 × Desk\n3 × Lamp\n18 boxes\n1 × Loveseat\n1 × Sofa", home)
        let snapshot = d.summary
        for key in ["I", "E", "quotedBoxes", "elsewhere"] {
            #expect(throws: OfferRowError(.occupied)) { try d.connect(2, to: key) }
        }
        #expect(throws: OfferRowError(.occupied)) { try d.omit("E") }
        #expect(throws: OfferRowError(.occupied)) { try d.omit("quotedBoxes") }
        #expect(throws: OfferRowError(.stale)) { try d.connect(7, to: "A") }
        #expect(d.summary == snapshot)
        try d.connect(2, to: "C")
        try d.connect(2, to: "D")
        #expect(d.summary.open.contains { $0.id == "C" })
        try d.omit("B")
        #expect(throws: OfferRowError(.occupied)) { try d.connect(4, to: "B") }
        try d.omit("B")
        try d.connect(5, to: "B")
        #expect(d.summary.changes.first { $0.id == "B" }?.lines.map(\.id) == [5])
        let named = home + [OfferListTarget(id: "Q", label: "box", room: "Work", expected: 2, filled: "")]
        let ambiguous = try read("8 boxes", named)
        #expect(ambiguous.links.isEmpty && ambiguous.summary.unused.first?.reason == .repeated)
        var tooMany = try read("90000 boxes\n20000 cartons", home)
        try tooMany.connect(1, to: "quotedBoxes")
        try tooMany.connect(2, to: "quotedBoxes")
        tooMany.approved = true
        tooMany.combined = true
        #expect(throws: OfferRowError(.range)) { try tooMany.checkedChanges() }
    }

    @Test func entireHouseholdAndBoundaries() throws {
        let targets = (1...205).map { i in
            OfferListTarget(id: "p\(i)", label: "Desk", room: "Room \(i)", expected: i <= 42 ? 2 : 1, filled: "")
        }
        let text =
            "Room,Item,Quantity\n"
            + (1...205).reversed().map { "Room \($0),Desk,\($0<=42 ? 2:1)" }.joined(separator: "\n")
        var d = try read(text, targets)
        #expect(d.summary.same.count == 205 && d.summary.open.isEmpty && d.summary.unused.isEmpty)
        d.approved = true
        let updates = try d.checkedChanges()
        #expect(updates.reduce(0) { $0 + $1.quantity } == 247)
        #expect(updates.first?.lines.first?.line == 206)
        let full = String(repeating: "1 x Desk\n", count: 500)
        #expect(try OfferRows.parse(full).count == 500)
        #expect(throws: OfferRowError(.rows, 501)) { try OfferRows.parse(full + "2 × Table") }
        #expect(throws: OfferRowError(.size)) { try OfferRows.parse(String(repeating: "é", count: 50001)) }
    }
}
