import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct LossLetterTests {
    private struct Sample: Decodable {
        struct Header: Decodable { let service, to, from, date, reference: String }
        struct Row: Decodable { let piece, detail, missing, damaged, money: String }
        let header: Header
        let rows: [Row]
        let totalCents: Int
        let untrusted, badID, nonmoney: [String]
        let expected: [String: String]
    }
    private func sample() throws -> Sample { try VectorFixtures.decode(Sample.self, fromVector: "loss-letter.json") }

    private func manual(spanish: Bool = false, practice: Bool = false) throws -> LossLetter {
        let data = try sample()
        var letter = LossLetter(spanish: spanish, practice: practice)
        letter.service = LossService(rawValue: data.header.service)
        letter.to = data.header.to
        letter.from = data.header.from
        letter.date = data.header.date
        letter.reference = data.header.reference
        for fields in data.rows {
            var line = try letter.begin()
            line.piece = fields.piece
            line.missing = fields.missing
            line.damaged = fields.damaged
            line.detail = fields.detail
            line.money = fields.money
            try letter.keep(line)
        }
        return letter
    }
    @Test(arguments: [false, true]) func sameLetterAsTheGuide(spanish: Bool) throws {
        let data = try sample()
        let letter = try manual(spanish: spanish)
        let review = try letter.review(in: nil)
        #expect(review.text == data.expected[spanish ? "es" : "en"])
        #expect(letter.total == data.totalCents && letter.reports.isEmpty)
        #expect(review.attachmentCount == 0 && letter.choices.isEmpty)
        var consent = LossConsent(review)
        #expect(!consent.ready)
        #expect(throws: LossProblem(.reviewFirst)) { try consent.approved(letter, in: nil) }
        consent.intent = true
        #expect(!consent.ready)
        consent.privateCopy = true
        #expect(consent.ready)
        let copy = try consent.approved(letter, in: nil)
        #expect(copy.text == review.text && copy.householdID == nil)
        var other = try manual(spanish: spanish)
        #expect(throws: LossProblem(.stale)) { try consent.approved(other, in: nil) }
        other = letter
        other.spanish.toggle()
        #expect(throws: LossProblem(.stale)) { try consent.approved(other, in: nil) }
        other = letter
        var line = other.lines[0]
        line.money = "42.14"
        try other.keep(line)
        #expect(throws: LossProblem(.stale)) { try consent.approved(other, in: nil) }
        #expect(other.total == letter.total + 1)
        other = letter
        other.service = .interstate
        #expect(throws: LossProblem(.stale)) { try consent.approved(other, in: nil) }
        let marked = try manual(spanish: spanish, practice: true).review(in: nil)
        #expect(marked.text.hasPrefix(letter.words[.practice] + "\n"))
        #expect(!review.text.contains(letter.words[.practice]))
    }

    @Test func sharedPrivacyCasesAndLocalSpelling() throws {
        let data = try sample()
        for field: LossWords.Key in [.to, .from, .reference, .piece, .detail] {
            for sample in data.untrusted {
                #expect(LossField.clean(field, sample) == nil, "\(field) must screen \(sample)")
            }
            #expect(LossField.clean(field, String(repeating: "a", count: LossWords.length(field) + 1)) == nil)
        }
        for id in data.badID + ["UNIT-205"] { #expect(LossField.clean(.reference, id) == nil, "Invalid ID \(id)") }
        for id in ["1290345749", "AJ-17", "BOL 12345678", "WB 7/22-4", "P_004/2024"] {
            #expect(LossField.clean(.reference, id) == id)
        }
        for name in ["Hộp gốm", "衣柜", "Table (3 ft.)", "Meera’s bowls", "Silla nº 2", "المرآة", "Lámpara de pie"] {
            #expect(LossField.clean(.piece, name) == name)
        }
        for raw in data.nonmoney { #expect(LossField.cents(raw) == nil, "Invalid USD \(raw)") }
        #expect(LossField.cents("$9,999,999.99") == 999_999_999)
        #expect(LossField.cents("0.01") == 1)
        #expect(LossField.cents("$12.5") == 1250)
    }
    @Test func noMissingServiceOrImpossibleLetterDates() throws {
        var letter = try manual()
        letter.service = nil
        #expect(letter.headerProblem == .init(.badService, .service))
        letter.service = .other
        for date in [
            "", "1899-10-11", "2200-01-01", "2027-02-29", "2100-02-29", "0000-00-00", "28-05-01", "2060-01-01\n",
        ] {
            letter.date = date
            #expect(letter.headerProblem == .init(.badDate, .date))
        }
        for date in ["2000-02-29", "1900-01-01", "2199-12-31", "2028-02-29"] {
            letter.date = date
            #expect(letter.headerProblem == nil)
        }
        letter.from = ""
        #expect(letter.headerProblem == .init(.required, .from))
        letter.to = "Access code 9999"
        let reason = try #require(letter.headerProblem)
        #expect(reason.field == .to && !reason.message(letter.words).contains("9999"))
    }
    @Test func deliberateDifferencesAndInvalidRowsDoNotChangeTheOriginal() throws {
        var letter = try manual()
        let initial = letter
        var row = letter.lines[0]
        for name in ["MESA DE ROBLE", "Mesa de RÓBLE", "  Mesa—de   roble. ", "Ｍｅｓａ de roble"] {
            row.piece = name
            #expect(throws: LossProblem(.duplicate, .piece, line: row.id)) { try letter.keep(row) }
        }
        row.piece = "Vase"
        for v in ["-1", "501", " 1", "1234", "1.0", "1\n", "00", "", "１０"] {
            row.missing = v
            #expect(throws: LossProblem.self) { try letter.keep(row) }
        }
        row.missing = "500"
        #expect(throws: LossProblem(.badCount, .damaged, line: row.id)) { try letter.keep(row) }
        row.missing = "1"
        row.detail = ""
        #expect(throws: LossProblem(.badLine, .detail, line: row.id)) { try letter.keep(row) }
        row.damaged = "0"
        row.money = "1.003"
        #expect(throws: LossProblem(.badAmount, .money, line: row.id)) { try letter.keep(row) }
        #expect(initial == letter)
        row.money = "1.02"
        try letter.keep(row)
        #expect(letter.lines[0].id == row.id && letter.total == 10_106)
        letter.remove(row.id)
        #expect(letter.total == 10_004)
        let last = try #require(letter.lines.last)
        letter.remove(last.id)
        #expect(throws: LossProblem(.empty)) { try letter.review(in: nil) }
    }
    @Test func hundredLinesNoOverflowOrGroupMultiplication() throws {
        var letter = try manual()
        for row in letter.lines { letter.remove(row.id) }
        for i in 1...100 {
            var row = try letter.begin()
            row.piece = "Chair \(i)"
            row.missing = "500"
            row.money = "9,999,999.99"
            try letter.keep(row)
        }
        #expect(throws: LossProblem(.limit)) { try letter.begin() }
        let result = try letter.review(in: nil)
        #expect(result.text.contains("$999,999,999.00 USD"))
        #expect(result.text.contains("100. Chair 100"))
        #expect(result.text.components(separatedBy: "Amount requested for this line").count == 101)
    }
}
