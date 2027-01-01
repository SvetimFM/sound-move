import Foundation
import Testing

@testable import HomerDomain

extension DepositSession {
    fileprivate mutating func accept(_ actions: Action...) {
        for action in actions { apply(action, from: page) }
    }
}

struct DepositSessionTests {
    @Test func mixedStatementAndReceiptStayIndependentThroughReview() throws {
        var s = DepositSession()
        s.accept(
            .choose(.place, .seattle), .choose(.kind, .refundable), .money(.paid, "1,800"),
            .choose(.statement, .breakdown))
        for (i, pair) in [(DepositReview.Word.carpet, "160"), (.damage, "120"), (.utility, "95")].enumerated() {
            if i > 0 { s.accept(.add) }
            let id = s.answers.lines[i].id
            s.accept(.reason(id, pair.0), .value(id, pair.1))
        }
        s.accept(
            .money(.refundPrinted, "1375"), .choose(.returned, .received), .money(.refundReceived, "1275"),
            .complete(true), .review)
        #expect(s.stage == .review && s.draft == nil)
        let report = try #require(s.result.report)
        #expect(report.amounts.map(\.cents) == [180000, 37500, 142500, 137500, 127500])
        #expect(report.differences.map(\.cents) == [5000, 10000])
        #expect(report.questions.contains(.askUtility))
        let review = s.page
        s.accept(.prepare)
        let text = try #require(s.draft)
        #expect(!text.contains("$") && !text.contains("Seattle"))
        let letter = s.page
        s.accept(.include(true))
        let copy = try #require(s.draft)
        #expect(copy.contains("$1,425.00") && !copy.contains("$50.00"))
        s.accept(.language)
        s.apply(.include(true), from: letter)
        s.apply(.back, from: review)
        #expect(s.spanish && !s.include && s.draft?.contains("alfombra") == true)
        s.accept(.include(true), .back, .prepare)
        #expect(!s.include && s.draft?.contains("$") == false)
        s.accept(.language)
        #expect(s.draft == text)
        s.accept(.back, .back, .money(.refundReceived, "1375"), .review)
        #expect(s.stage == .form && s.error("complete") == .checkRows)
        s.accept(.complete(true), .review)
        #expect(s.result.report?.differences.map(\.cents) == [5000, 0])
    }

    @Test func aDelayedEditOrHiddenFieldCannotChangeWhatWasReviewed() throws {
        var s = DepositSession()
        let original = s.page
        s.accept(.choose(.kind, .refundable), .choose(.statement, .clearPaper))
        s.apply(.choose(.kind, .alternative), from: original)
        s.accept(.money(.paid, "1234,56"), .money(.refundPrinted, "51.00"), .money(.refundReceived, "109"), .add)
        #expect(s.answers.kind == .refundable && s.answers.lines.count == 1 && s.answers.amount.isEmpty)
        let form = s.page
        s.accept(.review, .prepare, .include(true))
        let before = try #require(s.draft)
        s.apply(.money(.paid, "1000"), from: form)
        s.accept(.money(.paid, "22"), .choose(.place, .seattle), .remove(s.answers.lines[0].id), .complete(true))
        #expect(before == s.draft && before.contains("$1,234.56"))
        s.accept(.back, .back, .choose(.statement, .mixed), .money(.refundPrinted, "99"), .review)
        #expect(s.answers.written == "51.00" && s.result.report?.amounts.map(\.cents) == [123456])
        s.accept(.back, .choose(.kind, .alternative), .review, .prepare, .include(true))
        #expect(s.result.report?.questions == [.askFee] && !s.include)
        #expect(s.draft?.contains("$") == false)
    }

    @Test func noNumbersAreNeededToAskForRecords() throws {
        var s = DepositSession(spanish: true)
        s.accept(
            .choose(.place, .county), .choose(.kind, .refundable), .choose(.statement, .missing), .review, .prepare)
        let letter = try #require(s.draft)
        #expect(letter.contains("desglose") && !letter.contains("$"))
        #expect(s.result.report?.questions.contains(.askMail) == true)
        #expect(s.result.report?.contacts == [.localHelp, .waHelp])
        s.accept(.include(true))
        #expect(!s.include && s.draft == letter)
    }

    @Test func longListKeepsRowIdentityAndRechecksAfterAChange() throws {
        var s = DepositSession()
        s.accept(.choose(.kind, .refundable), .choose(.statement, .breakdown))
        for i in 0..<20 {
            if i > 0 { s.accept(.add) }
            let id = s.answers.lines[i].id
            s.accept(.reason(id, .damage), .value(id, i == 8 ? "\n1\n2" : "\(i+1)"))
        }
        s.accept(.add, .complete(true), .review)
        #expect(s.answers.lines.count == 20 && s.focus.field == "value-8" && s.error("value-8") == .positive)
        let row = s.answers.lines[8].id
        s.accept(.value(row, "2,00"))
        #expect(!s.answers.complete && s.result.repeated == [2, 9])
        s.accept(.review)
        #expect(s.focus.field == "complete")
        s.accept(.complete(true), .remove(row))
        let first = try #require(s.decision)
        s.accept(.reason(row, .staff), .add, .review)
        #expect(s.answers.lines[8].kind == .damage && s.stage == .form)
        s.resolve(first, discarding: false)
        #expect(s.answers.complete && s.answers.lines.count == 20)
        s.accept(.remove(row))
        let second = try #require(s.decision)
        s.resolve(first, discarding: true)
        #expect(s.decision == second && s.answers.lines.count == 20)
        s.resolve(second, discarding: true)
        s.accept(.value(row, "998"), .reason(row, .staff))
        #expect(s.answers.lines[8].value == "10" && s.answers.lines.count == 19)
        #expect(!s.answers.complete && s.result.repeated.isEmpty && s.focus.field == "kind-8")
    }

    @Test func removalOfTheOnlyRowRequiresClearEvidenceThereWereNoDeductions() {
        var s = DepositSession()
        s.accept(.choose(.kind, .refundable), .choose(.statement, .breakdown))
        s.accept(.remove(s.answers.lines[0].id), .complete(true), .review)
        #expect(s.error("lines") == .noRows && s.focus.field == "lines" && s.result.report == nil)
        s.accept(.choose(.statement, .clearPaper), .review)
        #expect(s.stage == .review && s.result.report?.amounts.map(\.cents) == [0])
    }

    @Test func discardDismissAndStaleActionsNeverShareAnotherRequest() throws {
        var s = DepositSession(spanish: true)
        s.accept(.choose(.kind, .refundable), .money(.paid, "2304"), .review, .prepare, .include(true))
        let current = try #require(s.draft)
        let page = s.page
        s.accept(.clear)
        let ask = try #require(s.decision)
        #expect(s.draft == nil)
        s.resolve(ask, discarding: false)
        #expect(s.draft == current && s.spanish && !s.finished)
        s.accept(.clear)
        s.resolve(try #require(s.decision), discarding: true)
        #expect(s.spanish && !s.changed && s.answers.paid.isEmpty && s.draft == nil)
        s.apply(.include(true), from: page)
        s.accept(.choose(.place, .county), .close)
        s.resolve(try #require(s.decision), discarding: true)
        s.accept(.choose(.kind, .refundable), .review, .prepare)
        #expect(!s.changed && s.finished && s.draft == nil && !s.include)
    }
}
