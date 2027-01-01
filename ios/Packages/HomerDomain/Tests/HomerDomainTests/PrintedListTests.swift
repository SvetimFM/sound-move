import Foundation
import Testing

@testable import HomerDomain

struct PrintedListTests {
    private func read(_ text: [String]) throws -> PrintedList {
        try PrintedList(text.map { .init($0, confidence: 0.94) })
    }

    @Test func B2554RecognizeOneItemPerPrintedLine() throws {
        var review = try read([
            "  2 x Chairs  ", "3 lámparas", "5 × Ollas", "4x Plates", "1×Sofá", "2 X Tables",
            "12 xylophones", "500 Shipping boxes", "1 Niño’s toy", "2 T-shirts",
        ])
        #expect(review.rows.map(\.label) == [
            "Chairs", "lámparas", "Ollas", "Plates", "Sofá", "Tables", "xylophones",
            "Shipping boxes", "Niño’s toy", "T-shirts",
        ])
        #expect(review.rows.compactMap(\.suggestedCount) == [2, 3, 5, 4, 1, 2, 12, 500, 1, 2])
        #expect(review.omitted == 0 && review.checked.isEmpty && review.pieces == 0)
        #expect(throws: PrintedListIssue.selection) { try review.plainList() }
        try review.keep(0)
        try review.keep(1)
        #expect(review.status == "2 lines checked · 5 pieces")
        #expect(try review.plainList() == "2 × Chairs\n3 × lámparas")
        try review.keep(0)
        #expect(review.pieces == 5)
        review.remove(1)
        #expect(review.status == "1 line checked · 2 pieces")
        review.remove(0)
        #expect(throws: PrintedListIssue.selection) { try review.plainList() }
    }

    @Test func B2555RequireAnExplicitQuantityForEachUncertainLine() throws {
        var list = try PrintedList([
            .init("Lamp", confidence: 1), .init("9 Lamps", confidence: 0.2),
            .init("3 Lamps", confidence: 0.8), .init("4 Lamps", confidence: .nan),
            .init("5 Lamps", confidence: 1.1), .init("7 Lamps", confidence: -.infinity),
        ])
        #expect(list.rows.map(\.suggestedCount) == [nil, nil, 3])
        #expect(list.omitted == 3)
        #expect(list.rows[1].detectedCount == 9 && list.rows[1].uncertain)
        for id in [0, 1] {
            #expect(throws: PrintedListIssue.count) { try list.keep(id) }
        }
        #expect(list.checked.isEmpty)
        try list.check(0, label: "Lamp", count: "1", on: list.page)
        try list.check(1, label: "Lamps", count: "2", on: list.page)
        #expect(try list.plainList() == "1 × Lamp\n2 × Lamps")
    }

    @Test func B2556AndB2557PrivateAndStructuredLinesStayOut() throws {
        let excluded = [
            "Door code 1011", "password", "2 × Gate code", "3 x código de acceso", "555-0100",
            "10 Main St", "123 Baker Street", "1 Apt", "1 calle Mayor", "123 Seattle WA", "call me",
            "test@example.com", "https://example.org", "Total due", "2 x Cash", "$37", "Cost 9", "May 30",
            "25 December", "12/01/27", "3 4", "3 x 4", "0 Lamp", "01 lamp", "5.5 lamps", "999 Lamps",
            "I x Lamps", "O x Lamps", "2 x 4 x Chair", "2 x Sofa\n3 Chairs", "Lamp\tchair", "7 × =SUM",
            "1 x +Chair", "[Kitchen]", "Kitchen:", "Living room", "2 x room", "Kitchen,Chair,3", "2 x Door\u{2066}",
            "2 x Chai\u{0000}r", "3 x Lamp\u{202e}", " ＋Table", "3 x Lamps\n", "2 x -=cmd",
            String(repeating: "A", count: 170),
        ]
        let review = try read(excluded + ["2 x Desk"])
        #expect(review.rows.map(\.label) == ["Desk"])
        #expect(review.omitted == excluded.count)
        #expect(throws: PrintedListIssue.unreadable) { try read(excluded) }
        #expect(throws: PrintedListIssue.unreadable) { try read([]) }
        #expect(throws: PrintedListIssue.limit) { try read(Array(repeating: "1 × Chair", count: 49)) }
    }

    @Test func B2558ThroughB2563CheckAndEditRepeatedRowsWithoutLosingSourceOrder() throws {
        var list = try read(["2 × Lamps", "CODE", "Sillón", "2 × Lamps", "1 × Mirror"])
        #expect(list.rows.map(\.id) == [0, 2, 3, 4])
        try list.keep(3)
        try list.check(2, label: "Sillón", count: "1", on: list.page)
        try list.keep(0)
        #expect(list.pieces == 5 && list.checked.count == 3)
        let original = try list.plainList()
        #expect(original == "2 × Lamps\n1 × Sillón\n2 × Lamps")
        for count in ["", " 2", "-3", "0", "000", "2,3", "1.0", "1e2", "501", "一", "O", " ٢ ", "12 34"] {
            #expect(throws: PrintedListIssue.count) { try list.check(0, label: "Lights", count: count, on: list.page) }
        }
        for label in ["Private\n4 lamps", "3 x Door", "Password", "Gate code", "3 × Chairs", "Art:", "-lamp", "2", ""] {
            #expect(throws: PrintedListIssue.label) { try list.check(0, label: label, count: "1", on: list.page) }
        }
        let second = try read(["1 Table"])
        #expect(throws: PrintedListIssue.changed) { try list.check(0, label: "Lights", count: "1", on: second.page) }
        #expect(throws: PrintedListIssue.changed) { try list.keep(1) }
        #expect(try list.plainList() == original)
        list.remove(3)
        try list.check(0, label: "Lights", count: "3", on: list.page)
        let accepted = try list.plainList()
        #expect(accepted == "3 × Lights\n1 × Sillón")
        let parsed = try RoomList.parse(accepted, format: .note, room: "Front room")
        #expect(parsed.map(\.quantity) == [3, 1])
        #expect(parsed.allSatisfy { $0.room == "Front room" && $0.type == .item && $0.disposition == .move })
    }

    @Test func B2563LimitedPageAtTheBoundary() throws {
        var list = try read(Array(repeating: "500 × Platos", count: PrintedList.limit))
        for row in list.rows.reversed() { try list.keep(row.id) }
        let text = try list.plainList()
        #expect(list.pieces == 24_000)
        #expect(try RoomList.parse(text, format: .note, room: "Test").count == PrintedList.limit)
    }

    @Test func B2730B2731ReadingWindowCoversThePageAndKeepsBothEnds() throws {
        for (w, h) in [(2500, 2500), (1200, 1675), (372, 2500), (2500, 50), (1, 2500), (1, 1), (10, 9)] {
            let top = try #require(PrintedList.Window(Int.min).pixels(width: w, height: h))
            let end = try #require(PrintedList.Window(Int.max).pixels(width: w, height: h))
            #expect(top.lowerBound == 0 && end.upperBound == h)
            var previous = top
            for step in stride(from: 0, through: 100, by: 5) {
                let band = try #require(PrintedList.Window(step).pixels(width: w, height: h))
                #expect(band.lowerBound >= previous.lowerBound && band.upperBound <= h)
                #expect(band.count > 0 && band.count == top.count)
                #expect(band.lowerBound <= previous.upperBound)
                previous = band
            }
            #expect(previous == end)
        }
        #expect(PrintedList.Window().pixels(width: 0, height: 25) == nil)
        #expect(PrintedList.Window().pixels(width: Int.max, height: Int.max) == nil)
        #expect(PrintedList.Window().pixels(width: 1, height: -1) == nil)
    }

    @Test func B2733B2734TypedCountsAndNamesHaveTheSameBoundary() throws {
        var list = PrintedList()
        #expect(throws: PrintedListIssue.selection) { try list.plainList() }
        for count in ["", "0", " 2", "01", "2.5", "two", "5O", "1\n", "501", "-2", "1,000"] {
            #expect(throws: PrintedListIssue.count) { try list.write("Chairs", count: count, window: .init()) }
        }
        for name in ["", "1 lamp", "Pin", "Lamps;4", "Chair\n2 Tables", "Código", "keyPad", "Gate code",
                     "Lamp\t5", "Sofa $200", "Deposit", "Calle Real", "Kitchen", "Calle", "BOX:", "A\u{202e}BC"] {
            #expect(throws: PrintedListIssue.label) { try list.write(name, count: "4", window: .init()) }
        }
        #expect(list.entries.isEmpty)
        try list.write("Lámparas", count: "1", window: .init())
        try list.write("Child’s chair", count: "500", window: .init(100))
        try list.write("T-shirts", count: "3", window: .init(37))
        #expect(try list.plainList() == "1 × Lámparas\n500 × Child’s chair\n3 × T-shirts")
        #expect(list.status == "3 lines checked · 504 pieces")
        #expect(list.checked.isEmpty && list.omitted == 0 && list.rows.isEmpty)
    }

    @Test func B2735ToB2739OrderAndStaleEqualEntries() throws {
        var list = try read(["2 lámparas", "3 chairs", "4 × lamps", "Door code"])
        try list.keep(2)
        try list.write("Tables", count: "2", window: .init(96))
        try list.write("Tables", count: "2", window: .init(96))
        try list.check(0, label: "lámparas", count: "1", on: list.page)
        #expect(list.omitted == 1 && list.lineCount == 4 && list.pieces == 9)
        #expect(try list.plainList() == "1 × lámparas\n4 × lamps\n2 × Tables\n2 × Tables")
        let old = list.entries[0], second = list.entries[1]
        #expect(old.id != second.id)
        try list.write("Tables", count: "2", window: .init(96), replacing: old)
        let current = list.entries[0]
        #expect(old.id == current.id && old != current)
        list.erase(old)
        #expect(throws: PrintedListIssue.changed) {
            try list.write("Lamps", count: "1", window: .init(), replacing: old)
        }
        #expect(list.entries.count == 2)
        try list.write("Table", count: "1", window: .init(99), replacing: current)
        #expect(list.entries[0].id == old.id && list.entries[1] == second)
        list.erase(second)
        #expect(throws: PrintedListIssue.changed) {
            try list.write("Tables", count: "2", window: .init(), replacing: second)
        }
        #expect(try list.plainList() == "1 × lámparas\n4 × lamps\n1 × Table")
    }

    @Test func B2738CheckedLimitIncludesTypedAndRecognizedLines() throws {
        var list = try read(Array(repeating: "1 Rug", count: PrintedList.limit))
        for row in list.rows.dropFirst() { try list.keep(row.id) }
        try list.write("Rug", count: "1", window: .init(21))
        let first = try #require(list.entries.first)
        #expect(list.lineCount == 48 && list.pieces == 48)
        #expect(throws: PrintedListIssue.checkedLimit) { try list.keep(0) }
        #expect(throws: PrintedListIssue.checkedLimit) { try list.write("Rug", count: "1", window: .init()) }
        try list.write("Mat", count: "2", window: .init(83), replacing: first)
        try list.check(1, label: "Rug", count: "2", on: list.page)
        #expect(list.pieces == 50)
        list.remove(1)
        try list.keep(0)
        #expect(list.pieces == 49 && list.lineCount == PrintedList.limit)
        #expect(try list.plainList().split(separator: "\n").count == PrintedList.limit)
    }
}

extension PrintedListTests {
    @Test func B2958PrintedTableTitlesInEitherLanguageNeverBecomeItemsOrSuggestCounts() throws {
        for title in ["Row Item Qty", "QTY.", "Quantity", "FILA", "Renglón", "Cantidad", "Descripción · Cant."] {
            var list = try read(["77 Sillas", "18 Boxes", title])
            #expect(list.rows.map(\.id) == [0, 1] && list.omitted == 1)
            #expect(list.rows.allSatisfy { $0.concern == .columns && $0.suggestedCount == nil })
            #expect(throws: PrintedListIssue.count) { try list.keep(0) }
            try list.check(0, label: "Sillas", count: "4", on: list.page)
            #expect(try list.plainList() == "4 × Sillas")
        }
        let simple = try read(["2 Row boats", "3 Boxes"])
        #expect(simple.rows.compactMap(\.suggestedCount) == [2, 3])
    }

    @Test func B2959ConsecutivePrefixesAndDeliberateMultiplicationSigns() throws {
        for start in [1, 2, 77, 496] {
            var list = try read((start..<(start + 5)).map { "  \($0)  Lamps" })
            #expect(list.rows.count == 5 && list.rows.allSatisfy { $0.concern == .numbering })
            for row in list.rows {
                #expect(row.detectedCount == start + row.id && row.suggestedCount == nil)
                #expect(throws: PrintedListIssue.count) { try list.keep(row.id) }
            }
            #expect(list.checked.isEmpty)
        }
        let marked = try read(["1x Sillas", "2 X Tables", "3×Sofa", "4 × Lámparas", "5 Xylophones"])
        #expect(marked.rows.compactMap(\.suggestedCount) == [1, 2, 3, 4, 5])
        let gap = try read(["1 Lamp", "2 Lamps", "Code 0000", "3 Lamps", "4 Lamps", "1 Rug"])
        #expect(gap.rows.compactMap(\.suggestedCount) == [1, 2, 3, 4, 1])
        let mixed = try read(["2 × Chair", "3 Chair", "4 Chair", "5 Chair", "2 Chair", "3 × Chair"])
        #expect(mixed.rows.map(\.suggestedCount) == [2, nil, nil, nil, 2, 3])
    }

    @Test func B2960WeakOrMissingEvidenceCanNeverBePromotedByTheImage() throws {
        var list = try PrintedList([.init("2 Chairs", confidence: 1), .init("3 Plates", confidence: 0.6),
                                    .init("Lamp", confidence: 1), .init("Code 0000", confidence: 1)])
        let original = list
        try list.checkImage(bands: [0: 0.7...0.8, 1: 0.5...0.6, 2: 0.2...0.3, 3: 0.05...0.10],
                            visible: [1, 2])
        #expect(list.rows.map(\.concern) == [.noStrip, .uncertain, nil])
        #expect(list.rows.allSatisfy { $0.suggestedCount == nil })
        try list.checkImage(bands: [0: 0.7...0.8, 1: 0.5...0.6, 2: 0.2...0.3], visible: [0, 1, 2])
        #expect(list.rows.allSatisfy { $0.suggestedCount == nil })
        try list.check(0, label: "Chairs", count: "1", on: list.page)
        #expect(throws: PrintedListIssue.changed) { try list.checkImage(bands: [:], visible: []) }
        #expect(try list.plainList() == "1 × Chairs")
        for bad in [0.8...0.8, -0.2...0.2, 0.2...2, 0.1...Double.infinity] {
            var invalid = original
            try invalid.checkImage(bands: [0: bad], visible: [0])
            #expect(invalid.rows.first?.concern == .noStrip)
        }
    }

    @Test func B2961CheckBandsOfExcludedNumbersAndTextButNeverRetainThem() throws {
        let plain = try read(["78 Boxes", "Gate code 0000", "4", "2 Shelves"])
        for (band, blocked) in [
            (0.375...0.625, true), (0.25...0.50, true), (0.40...0.41, true),
            (0.251...0.376, false), (0.20...0.375, false), (0.66...0.75, false)
        ] {
            var list = plain
            try list.checkImage(bands: [0: 0.375...0.625, 1: band, 2: 0.05...0.1, 3: 0.05...0.1],
                                visible: [0, 3])
            #expect(list.rows.map(\.id) == [0, 3] && list.omitted == 2)
            #expect(list.rows[0].suggestedCount == (blocked ? nil : 78))
            #expect(list.rows[1].concern == .columns)
            #expect(!String(reflecting: list).contains("Gate code"))
        }
    }

    @Test func B2971ConfidentDigitsAreInsufficientWhenTheExamplesShareALine() throws {
        var sheet = try read(["2 Chairs", "4 Platos", "3 Lamps"])
        let visible: Set<Int> = [0, 1, 2]
        let ranges = [0: 0.7...0.8, 1: 0.5...0.6, 2: 0.3...0.4]
        try sheet.checkImage(bands: ranges, visible: visible)
        #expect(ScannerCheck.Matches(sheet, visible: visible).complete)
        try sheet.checkImage(bands: [0: 0.7...0.8, 1: 0.72...0.78, 2: 0.3...0.4], visible: visible)
        let result = ScannerCheck.Matches(sheet, visible: visible)
        #expect(!result.complete && result.uncertain == [.chairs, .plates] && result.exact == [.lamps])
    }

    @Test func B2962WindowContainsTheDetectedCenterEvenOnANarrowReceipt() throws {
        typealias Window = PrintedList.Window
        for width in [1, 120, 980, 2500] {
            for height in [1, 2, 13, 20, 21, 99, 780, 1731, 2500] {
                for y in 0..<height {
                    let middle = 1 - (Double(y) + 0.5) / Double(height)
                    guard let window = Window.near(middle, width: width, height: height),
                          let pixels = window.pixels(width: width, height: height), pixels.contains(y)
                    else { Issue.record("Missed a row at \(width) × \(height), y = \(y)"); return }
                }
                let top = try #require(Window.near(1, width: width, height: height))
                let bottom = try #require(Window.near(0, width: width, height: height))
                #expect(top.pixels(width: width, height: height)?.lowerBound == 0)
                #expect(bottom.pixels(width: width, height: height)?.upperBound == height)
            }
        }
        for invalid in [Double.nan, .infinity, -.infinity, -0.1, 1.01] {
            #expect(Window.near(invalid, width: 800, height: 800) == nil)
        }
        #expect(Window.near(0.8, width: 2501, height: 100) == nil)
        #expect(Window.near(0.2, width: 100, height: 0) == nil)
    }
}
