import Foundation
import Testing

@testable import HomerDomain

@Suite struct DepositReviewTests {
    private typealias Word = DepositWords.Phrase
    private struct Input: Decodable {
        let place: String?
        let kind: String?
        let statement: String?
        let returned: String?
        let checklist: String?
        let paid: String?
        let written: String?
        let amount: String?
        let lines: [[String]]?
        let complete: Bool?

        func sheet() throws -> DepositReview {
            func key(_ text: String) throws -> Word { try #require(Word(rawValue: text)) }
            var sheet = DepositReview()
            if let place { sheet.place = try key(place) }
            if let kind { sheet.kind = try key(kind) }
            if let statement { sheet.statement = try key(statement) }
            if let returned { sheet.returned = try key(returned) }
            if let checklist { sheet.checklist = try key(checklist) }
            sheet.paid = paid ?? ""
            sheet.amount = amount ?? ""
            sheet.written = written ?? ""
            if let lines {
                sheet.lines = try lines.map { row in
                    try #require(row.count == 2)
                    return try DepositReview.Line(kind: key(row[0]), value: row[1])
                }
            }
            sheet.complete = complete ?? false
            return sheet
        }
    }

    private struct Values: Decodable {
        struct Price: Decodable {
            let text: String
            let amount: Int?
        }
        struct Figure: Decodable {
            let key: String
            let detail: String?
            let cents: Int
        }
        struct Answer: Decodable {
            let title: String
            let input: Input
            let amounts: [Figure]
            let differences: [Figure]
            let yes: [String]
            let no: [String]
            let `repeat`: [Int]
        }
        struct Unfinished: Decodable {
            let title: String
            let input: Input
            let errors: [String]
        }
        let money: [Price]
        let valid: [Answer]
        let invalid: [Unfinished]
    }

    private func suite() throws -> Values {
        try VectorFixtures.decode(Values.self, fromVector: "deposit-review.json")
    }

    @Test func sameCentsForEnglishAndSpanishWithPastedJunkRejected() throws {
        let rows = try suite().money
        #expect(rows.count >= 60)
        for row in rows {
            #expect(DepositReview.cents(row.text) == row.amount)
            #expect(DepositReview.cents(row.text, positive: true) == (row.amount == 0 ? nil : row.amount))
        }
        #expect(DepositReview.cents(String(repeating: "1", count: 4000)) == nil)
    }

    @Test func questionsStaySeparateFromTheNumbersAndReferences() throws {
        let examples = try suite().valid
        #expect(examples.count >= 20)
        for row in examples {
            let form = try row.input.sheet()
            let original = form
            let check = form.analyze()
            let report = try #require(check.report, Comment(rawValue: row.title))
            #expect(check.errors.isEmpty)
            #expect(check.repeated == row.repeat)
            #expect(report.amounts.map(\.key.rawValue) == row.amounts.map(\.key))
            #expect(report.amounts.map(\.cents) == row.amounts.map(\.cents))
            #expect(report.differences.map(\.key.rawValue) == row.differences.map(\.key))
            #expect(report.differences.map(\.detail.rawValue) == row.differences.compactMap(\.detail))
            #expect(report.differences.map(\.cents) == row.differences.map(\.cents))
            let included = [report.questions, report.notes, report.guidance, report.sources, report.contacts].flatMap {
                $0
            }
            let labels = Set(included.map(\.rawValue))
            #expect(labels.isSuperset(of: row.yes))
            #expect(labels.isDisjoint(with: row.no))
            for spanish in [false, true] {
                let t = DepositWords(spanish: spanish)
                let draft = report.request(t)
                #expect(draft.contains(t(.letterEnd)))
                #expect(!draft.contains("$") && !draft.contains("https:") && !draft.contains("@"))
                #expect(!draft.contains(where: { $0.isNumber }))
                for key in report.questions { #expect(draft.contains(t(key))) }
                for key in included where !report.questions.contains(key) { #expect(!draft.contains(t(key))) }
                let expanded = report.request(t, include: true)
                #expect(expanded.contains("$") == !report.amounts.isEmpty)
                for figure in report.amounts { #expect(expanded.contains(MoveMoney.usd(figure.cents))) }
            }
            #expect(form == original)
        }
    }

    @Test func incompleteDeductionsDoNotCreateAStatementOrRequest() throws {
        let cases = try suite().invalid
        #expect(cases.count >= 18)
        for row in cases {
            let check = try row.input.sheet().analyze()
            #expect(check.report == nil)
            #expect(check.errors.map(\.field) == row.errors)
            for problem in check.errors { #expect(check.error(for: problem.field) == problem.message) }
        }
    }

    @Test func locationAndChargeTypeSelectTheRightQuestionsInBothLanguages() throws {
        var count = 0
        for place in DepositWords.places {
            for kind in DepositWords.kinds {
                for statement in DepositWords.statements {
                    for returned in DepositWords.returns {
                        for reason in [Word.damage, .carpet, .staff, .utility, .rent] {
                            var check = DepositReview()
                            check.place = place
                            check.kind = kind
                            check.statement = statement
                            check.returned = returned
                            check.paid = "300.25"
                            check.written = "100.25"
                            check.amount = "100.25"
                            check.lines = [.init(kind: reason, value: "200.00")]
                            check.complete = true
                            let report = try #require(check.analyze().report)
                            let state = place != .elsewhere
                            let deposit = kind == .refundable
                            let listed = deposit && statement == .breakdown
                            let damage = [Word.damage, .carpet, .staff].contains(reason)
                            #expect(report.guidance.contains(.waTime) == (state && deposit))
                            #expect(report.guidance.contains(.waFee) == (state && kind == .alternative))
                            #expect(report.contacts.contains(.seattleHelp) == (place == .seattle))
                            #expect(report.contacts.contains(.localHelp) == (place == .seattle || place == .county))
                            #expect(report.contacts.contains(.waHelp) == state)
                            #expect(report.guidance.contains(.waDamage) == (state && listed && damage))
                            #expect(report.guidance.contains(.waOther) == (state && listed && !damage))
                            #expect(report.questions.contains(.askCarpet) == (listed && reason == .carpet))
                            #expect(report.questions.contains(.askStaff) == (listed && reason == .staff))
                            #expect(report.questions.contains(.askRent) == (listed && reason == .rent))
                            let amounts = report.amounts.map(\.key)
                            #expect(amounts.contains(.refundReceived) == (deposit && returned != .unknownReturn))
                            #expect(
                                amounts.contains(.remains)
                                    == (deposit && (statement == .clearPaper || statement == .breakdown)))
                            #expect(amounts.isEmpty == !deposit)
                            #expect(!report.questions.isEmpty)
                            for spanish in [false, true] {
                                let t = DepositWords(spanish: spanish)
                                let draft = report.request(t)
                                #expect(!draft.contains("$"))
                                #expect(report.questions.allSatisfy { draft.contains(t($0)) })
                            }
                            count += 1
                        }
                    }
                }
            }
        }
        #expect(count == 1200)
    }

    @Test func correctNumbersAreNotAnApprovalAndUnknownAmountsStayUnknown() throws {
        var check = DepositReview()
        #expect(!check.dirty)
        check.paid = "250"
        check.kind = .refundable
        check.statement = .clearPaper
        check.returned = .nothing
        #expect(check.dirty)
        let first = try #require(check.analyze().report)
        #expect(first.differences.first?.detail == .directLess)
        check.returned = .unknownReturn
        check.amount = "250"
        let waiting = try #require(check.analyze().report)
        #expect(waiting.differences.isEmpty && waiting.notes.contains(.waitReturn))
        check.returned = .received
        let match = try #require(check.analyze().report)
        #expect(match.differences.first?.detail == .directEqual)
        #expect(match.notes.contains(.limits))
        check.kind = .alternative
        let fee = try #require(check.analyze().report)
        #expect(fee.amounts.isEmpty && !fee.request(.init(), include: true).contains("$"))
    }

    @Test func selectedHelpUsesReviewedContactsAndSources() {
        #expect(Word.waHelp.contact?.phone == "206-694-6767")
        #expect(Word.seattleHelp.contact?.phone == "206-684-5700")
        #expect(Word.localHelp.contact?.phone == "206-443-9603")
        let allowed: Set<String> = ["www.seattle.gov", "app.leg.wa.gov", "kcdrc.org", "www.solid-ground.org"]
        for key in Word.allCases {
            for spanish in [false, true] {
                let text = DepositWords(spanish: spanish)(key)
                #expect(!text.isEmpty)
            }
            if let url = key.url {
                #expect(url.scheme == "https")
                #expect(allowed.contains(url.host ?? ""))
            }
        }
    }
}
