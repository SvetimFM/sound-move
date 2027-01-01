import Foundation
import Testing
@testable import HomerDomain

struct PrintedOfferTests {
    @Test func B2773B2776OfferNamesAndCountsSurviveBothParsers() throws {
        for (name, qty) in [
            ("Dining chairs", "4"), ("Platos", "2"), ("Lámparas", "3"), ("Cajas", "18"),
            ("Boxes", "18"), ("Café tables", "31"), ("Desk", "500"),
        ] {
            var page = PrintedList()
            try page.write(name, count: qty, window: .init(45))
            let text = try page.offerLines()
            #expect(text == "\(qty) × \(name)")
            let parsed = try OfferRows.parse(text)
            #expect(parsed.count == 1)
            let row = try #require(parsed.first)
            #expect(row.count == Int(qty) && row.label == name && row.room.isEmpty)
            #expect(row.page == nil && row.issue == nil)
        }
    }

    @Test func B2774B2776B2783SelectionsOnlyNoPageNoInventedEvidence() throws {
        var page = try PrintedList([
            .init("77 Dining chairs", confidence: 1),
            .init("Door code 0000", confidence: 1),
            .init("Lamp", confidence: 1),
            .init("18 Boxes", confidence: 1),
        ])
        #expect(throws: PrintedListIssue.selection) { try page.offerLines() }
        try page.check(0, label: "Dining chairs", count: "4", on: page.page)
        try page.write("Boxes", count: "18", window: .init(100))
        #expect(try page.offerLines() == "4 × Dining chairs\n18 × Boxes")
        #expect(page.lineCount == 2 && page.pieces == 22)
        let rows = try OfferRows.parse(page.offerLines())
        #expect(rows.map(\.count) == [4, 18])
        #expect(rows.map(\.line) == [1, 2])
        #expect(rows.allSatisfy { $0.page == nil && $0.issue == nil })
        #expect(rows[1].carton == .all)
    }

    @Test func B2775B2776RefuseQualifiersAndReinterpretedSpacingAcrossTheHandoff() throws {
        for name in ["Lamps excluded", "Optional chairs", "Chairs  red", "Not moving", "Extra tables"] {
            var page = PrintedList()
            try page.write("Sillas", count: "2", window: .init())
            try page.write(name, count: "1", window: .init())
            #expect(throws: PrintedListIssue.offerLine) { try page.offerLines() }
        }
    }

    @Test func B2773B2775B2792NoImplicitOneZeroTotalsOrContactLines() throws {
        var page = PrintedList()
        for value in ["", "0", "501", "9.9", "1-2", "13A", "$2", " 2", "two"] {
            #expect(throws: PrintedListIssue.count) { try page.write("Desk", count: value, window: .init()) }
        }
        for name in ["Door code", "Price", "Total", "CÓDIGO", "Desk\n2 × Bed", "3 Chairs", "Cash", "Deposit"] {
            #expect(throws: PrintedListIssue.label) { try page.write(name, count: "9", window: .init()) }
        }
        #expect(page.lineCount == 0)
        for i in 0..<PrintedList.limit {
            try page.write(i.isMultiple(of: 2) ? "Silla" : "Lamp", count: "2", window: .init(i))
        }
        let rows = try OfferRows.parse(page.offerLines())
        #expect(rows.count == PrintedList.limit)
        #expect(rows.filter { $0.label == "Lamp" }.count == 24)
        #expect(rows.allSatisfy { $0.issue == nil && $0.count == 2 })
    }
}
