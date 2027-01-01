import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private struct PriceSamples: Decodable {
    struct Line: Decodable {
        let number: Int
        let role, note: String
        let label: String?
        let cents: Int?
        let shown: Bool
    }
    struct Answer: Decodable {
        let total, deposit, sum, difference: Int?
        let charges, credits, count, left: Int
        let depositAbove, example: Bool
    }
    struct Case: Decodable {
        let text: String
        let issue: String?
        let ignored: Int
        let lines: [Line]
        let comparison: Answer?
    }
    struct Boundary: Decodable {
        let text, field, row: String
        let value: Int
        let expected: Bool
    }
    let boundaries: [Boundary]
    let cases: [Case]
    let questions: [String]
    static func read() throws -> Self {
        try VectorFixtures.decode(Self.self, fromVector: "charge-review.json")
    }
}

struct ChargeReaderTests {
    @Test func theSamePriceLinesHaveTheSameMeaningInBothClients() throws {
        let samples = try PriceSamples.read()
        #expect(samples.cases.count >= 47)
        for (index, sample) in samples.cases.enumerated() {
            if let issue = sample.issue {
                let name = issue == "private" ? "sensitive" : issue == "none" ? "noEntries" : issue
                let expected = try #require(ChargeWords.Phrase(rawValue: name))
                #expect(throws: ChargeIssue(expected)) { try ChargeSheet.read(sample.text) }
                continue
            }
            let sheet = try ChargeSheet.read(sample.text)
            #expect(sheet.ignored == sample.ignored, "Sample \(index)")
            #expect(sheet.lines.count == sample.lines.count, "Sample \(index)")
            for (row, expected) in zip(sheet.lines, sample.lines) {
                let source = try #require(row.source)
                let context = "Sample \(index), line \(expected.number)"
                #expect(source.number == expected.number, "\(context)")
                #expect(row.role.rawValue == expected.role, "\(context)")
                #expect(row.amount?.amountCents == expected.cents, "\(context)")
                #expect(row.label == (expected.label ?? ""), "\(context)")
                #expect(source.note.rawValue == expected.note, "\(context)")
                #expect((source.excerpt != nil) == expected.shown, "\(context)")
                if let amount = row.amount { #expect(amount.currency == "USD") }
            }
            guard let expected = sample.comparison else {
                #expect(throws: ChargeIssue.self) { try sheet.result() }
                continue
            }
            let answer = try sheet.result()
            #expect(answer.charges.amountCents == expected.charges)
            #expect(answer.credits.amountCents == expected.credits)
            #expect(answer.sum?.amountCents == expected.sum)
            #expect(answer.total?.amountCents == expected.total)
            #expect(answer.deposit?.amountCents == expected.deposit)
            #expect(answer.difference?.amountCents == expected.difference)
            #expect(answer.count == expected.count && answer.left == expected.left)
            #expect(answer.depositAbove == expected.depositAbove)
            #expect(answer.example == expected.example)
            for spanish in [true, false] {
                let w = ChargeWords(spanish: spanish)
                let summary = answer.summary(w)
                if let gap = expected.difference {
                    #expect(summary.hasPrefix(w(gap == 0 ? .match : (gap > 0 ? .higher : .lower))))
                    #expect(answer.question == (gap == 0 ? .sameQuestion : .gapQuestion))
                } else {
                    #expect(summary == w(expected.sum == nil ? .noSum : .noTotal))
                    #expect(answer.question == .handQuestion)
                }
            }
        }
    }

    @Test func aCompleteHourlyPriceAndASeparateQualificationHaveDifferentEffects() throws {
        let examples = try PriceSamples.read().boundaries
        #expect(examples.count >= 91)
        for (i, item) in examples.enumerated() {
            let index = try #require(item.text.components(separatedBy: "\n").firstIndex(of: item.row))
            let role = item.field == "line" ? "charge" : item.field
            let sheet = try ChargeSheet.read(item.text)
            let row = try #require(sheet.lines.first(where: { $0.source?.number == index + 1 }))
            if item.expected {
                #expect(row.role.rawValue == role && row.amount?.amountCents == item.value, "Boundary \(i)")
            } else {
                #expect(row.role == .open && row.amount == nil, "Boundary \(i)")
            }
        }
    }

    @Test func aLimitRefundOrConditionIsNotAnAdditionalCharge() throws {
        let labels = try PriceSamples.read().questions
        #expect(labels.count >= 36)
        for label in labels {
            let sheet = try ChargeSheet.read("\(label): $150.00")
            #expect(sheet.lines.count == 1)
            #expect(sheet.audit.included == 0, "\(label)")
            #expect(throws: ChargeIssue.self) { try sheet.result() }
            #expect(throws: ChargeIssue.self) { try ChargeSheet().appending(.charge, label, "150") }
        }
        let storage = try ChargeSheet().appending(.charge, "Storage, up to 30 days", "450")
        #expect(try storage.result().sum?.amountCents == 45_000)
    }

    @Test func aHiddenLineCannotTravelIntoAResult() throws {
        let original = "Call 206-555-0141 about $100\nMoving service $125.25\nTotal $125.25"
        let sheet = try ChargeSheet.read(original)
        let line = try #require(sheet.lines.first)
        #expect(line.source?.note == .hidden && line.source?.excerpt == nil && line.label.isEmpty)
        #expect(line.amount == nil && line.role == .open)
        #expect(!String(reflecting: sheet).contains("555-0141"))
        let omitted = try sheet.changingInclusion(line.id, revision: sheet.revision, include: false)
        let answer = try omitted.result()
        #expect(answer.difference?.amountCents == 0 && answer.left == 1)
        let value = String(reflecting: answer)
        #expect(!value.contains("555-0141") && !value.contains("Moving service"))
        #expect(!value.contains(line.id.uuidString))
    }

    @Test func apartmentNumbersStayOffPriceRows() throws {
        for label in [
            "Apt 9", "Delivery apt. 2", "Mudanza apto. 7", "Delivery suite 3", "Traslado piso 8", "Unit ４",
            "Shuttle Apt 2", "Delivery 32 Via Corte",
        ] {
            #expect(throws: ChargeIssue.self) { try ChargeSheet().appending(.charge, label, "25") }
            let s = try ChargeSheet.read("\(label) $25\nTotal $25")
            let row = try #require(s.lines.first)
            #expect(row.role == .open && row.source?.note == .hidden && row.source?.excerpt == nil, "\(label)")
            #expect(!String(reflecting: s).contains(label))
        }
    }
    @Test func manualAmountsRespectBothDirectionAndMeaning() throws {
        let sheet = ChargeSheet()
        for label in [
            "Code 8686", "SMS", "Phone 206-555-0111", "Total", "Depósito", "Balance due", "Fee $250", "2 x $40",
            "Apt 9", "$", "...", "Fuel 45.00", "tarifa por hora", "a\u{2066}b", "ABC\nDEF",
        ] {
            #expect(throws: ChargeIssue.self) { try sheet.appending(.charge, label, "350") }
        }
        for bad in [
            "-0", "-0.00", "+5", "0", "0.00", "€12.00", "1,00", "--45.26", "$45.90-", "25,12.09", "1.254", "10_000",
            "10000000", ".02", "",
        ] {
            #expect(throws: ChargeIssue.self) { try sheet.appending(.credit, "Discount", bad) }
        }
        for bad in ["Discount", "Reembolso", "Crédito", "Ahorro", "Fuel credit", "Refund", "Packing discount"] {
            #expect(throws: ChargeIssue.self) { try sheet.appending(.charge, bad, "100") }
        }
        for role in [ChargeRole.charge, .total, .deposit] {
            #expect(throws: ChargeIssue(.direction)) { try sheet.appending(role, "Boxes", "-2") }
            let row = try sheet.appending(role, "Boxes", "0")
            #expect(row.lines.first?.amount?.amountCents == 0)
        }
        for text in ["$1,200.10", "(1,200.10)", "−1200.1", "1200.10 USD", "-1,200.10"] {
            let net = try sheet.appending(.credit, "Credit", text).result()
            #expect(net.charges.amountCents == 0 && net.credits.amountCents == 120010)
            #expect(net.sum?.amountCents == -120010 && net.negative)
            #expect(net.total == nil && net.deposit == nil && net.difference == nil)
        }
    }

    @Test func boundsAreRejectionsAndArithmeticStaysExact() throws {
        let rows = Array(repeating: "Labor $9,999,999.99", count: 500)
        let selected = (rows + ["Total $0", "Deposit $100"]).joined(separator: "\n")
        let sheet = try ChargeSheet.read(selected)
        #expect(sheet.lines.count == 502 && sheet.audit.repeated.count == 500)
        let answer = try sheet.result()
        #expect(answer.sum?.amountCents == 499_999_999_500)
        #expect(answer.difference?.amountCents == -499_999_999_500)
        #expect(answer.depositAbove)
        #expect(throws: ChargeIssue(.tooMany)) { try ChargeSheet.read(selected + "\nBoxes $1") }
        #expect(throws: ChargeIssue(.tooMany)) { try sheet.appending(.charge, "Boxes", "1") }
        let omitted = try sheet.changingInclusion(sheet.lines[0].id, revision: sheet.revision, include: false)
        let full = try omitted.appending(.charge, "Boxes", "2")
        #expect(throws: ChargeIssue(.tooMany)) {
            try full.changingInclusion(sheet.lines[0].id, revision: full.revision, include: true)
        }
        #expect(throws: ChargeIssue(.tooLong)) { try ChargeSheet.read(String(repeating: "ñ", count: 100_001)) }
        #expect(throws: ChargeIssue(.tooLong)) {
            try ChargeSheet.read("Labor $15" + String(repeating: "\n", count: 5000))
        }
        #expect(throws: ChargeIssue(.longRow)) {
            try ChargeSheet.read("Labor " + String(repeating: "x", count: 301) + " $1")
        }
    }
}

extension ChargeSheet {
    func appending(_ role: ChargeRole, _ label: String, _ price: String) throws -> Self {
        var change = adding()
        change.role = role
        change.label = label
        change.price = price
        return try applying(change)
    }
    func result() throws -> ChargeComparison { try compare(revision: revision, reviewed: true, repeats: true) }
}
