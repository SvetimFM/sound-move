import Foundation
import Testing

@testable import HomerDomain

struct ChargeReviewFlowTests {
    @Test func aLateTextBindingCannotReplaceTheNewPriceEvenForTheSameUnchangedLine() async throws {
        var flow = ChargeReview()
        flow.typePaste("Packing $45\nTotal $45")
        flow.beginReading()
        let request = try #require(flow.reading)
        flow.finishReading(await request.run())
        let prior = flow.sheet.revision
        let row = flow.sheet.lines[0].id
        flow.beginEdit(row, revision: prior)
        let original = try #require(flow.edit)
        flow.ask(.cancelEdit)
        flow.beginEdit(row, revision: prior)
        let draft = try #require(flow.edit)
        #expect(original.id != draft.id && !draft.changed)
        flow.update(draft.id) { $0.price = "51" }
        flow.update(original.id) { $0.price = "999" }
        flow.update(draft.id) { $0 = original }
        flow.keepEdit(original.id)
        #expect(flow.screen == .edit && flow.edit?.price == "51" && flow.sheet.revision == prior)
        flow.keepEdit(draft.id)
        #expect(flow.sheet.lines[0].amount?.amountCents == 5100 && flow.selection == row)
        flow.beginEdit(row, revision: prior)
        #expect(flow.screen == .lines && flow.issue == .changed)
        flow.beginEdit(nil, revision: prior)
        #expect(flow.screen == .lines && flow.edit == nil)
    }

    @Test func removingAPricePicksTheNearestRemainingLineAndKeepsFlaggedWorkVisible() async throws {
        var flow = ChargeReview()
        let ignored = Array(repeating: "Rate: $45 per hour", count: 25)
        flow.typePaste((ignored + ["Packing $20", "Packing $25", "New price $55"]).joined(separator: "\n"))
        flow.beginReading()
        let request = try #require(flow.reading)
        flow.finishReading(await request.run())
        flow.toggleFlagged()
        let conflict = try #require(flow.page.rows.last)
        flow.exclude(conflict.id, revision: flow.sheet.revision)
        #expect(flow.page.focused && flow.page.rows.count == 2 && flow.selection == flow.page.rows.first?.id)
        let first = try #require(flow.page.rows.first)
        flow.exclude(first.id, revision: flow.sheet.revision)
        #expect(!flow.page.focused && flow.page.index == 3 && flow.selection == first.id)
        flow.beginEdit(nil, revision: flow.sheet.revision)
        let edit = try #require(flow.edit)
        flow.update(edit.id) {
            $0.role = .deposit
            $0.price = "10.00"
        }
        flow.keepEdit(edit.id)
        let last = try #require(flow.page.rows.last)
        #expect(last.position == 29 && flow.selection == last.id)
        let deletion = ChargeReview.Decision.remove(last.id, flow.sheet.revision)
        flow.exclude(last.id, revision: flow.sheet.revision)
        flow.resolve(deletion, proceed: true)
        #expect(flow.page.rows.last?.id == conflict.id && flow.selection == conflict.id)
    }

    @Test func aLaterPasteWinsAndAnExampleHasNoAuthority() async throws {
        var flow = ChargeReview()
        flow.typePaste("Fuel $30\nTotal $500")
        flow.practice()
        #expect(flow.sheet.example && flow.hasDraft && !flow.canRead)
        let demo = flow.sheet.revision
        flow.check(true, revision: demo)
        flow.compare(demo)
        #expect(flow.result?.example == true)
        flow.spanish = true
        flow.leavePractice()
        #expect(flow.spanish && flow.screen == .start && flow.paste.hasPrefix("Fuel $30"))
        flow.beginReading()
        let slow = try #require(flow.reading)
        flow.beginReading()
        #expect(flow.reading?.id == slow.id)
        flow.ask(.close)
        flow.resolve(.close, proceed: false)
        #expect(flow.reading == nil && flow.canRead)
        flow.typePaste("Total $39.00\nBoxes $39")
        flow.beginReading()
        let next = try #require(flow.reading)
        flow.finishReading(await slow.run())
        #expect(flow.reading?.id == next.id && flow.screen == .start)
        flow.finishReading(await next.run())
        let own = flow.sheet.revision
        #expect(!flow.sheet.example && flow.paste.isEmpty && flow.reading == nil)
        flow.finishReading(await slow.run())
        flow.check(true, revision: demo)
        flow.compare(own)
        #expect(flow.result == nil && flow.issue == .confirm)
        flow.check(true, revision: own)
        flow.compare(own)
        #expect(flow.result?.difference?.amountCents == 0 && flow.result?.total?.amountCents == 3900)
        flow.revisit()
        #expect(flow.result == nil && !flow.reviewed && !flow.canCompare)
        flow.ask(.close)
        flow.resolve(.close, proceed: true)
        #expect(flow.finished && flow.sheet.lines.isEmpty && flow.paste.isEmpty)
        flow.finishReading(await next.run())
        flow.typePaste("Total $150")
        flow.practice()
        #expect(flow.sheet.lines.isEmpty && flow.paste.isEmpty)
    }

    @Test func manualEntryRemovalAndBackAllRequireTheRightConfirmation() throws {
        var flow = ChargeReview(spanish: true)
        flow.typePaste("Total $40")
        flow.ask(.manual)
        #expect(flow.decision == .manual)
        flow.resolve(.manual, proceed: false)
        #expect(flow.screen == .start && flow.paste == "Total $40")
        flow.ask(.manual)
        flow.resolve(.manual, proceed: true)
        #expect(flow.screen == .edit && flow.paste.isEmpty)
        let entry = try #require(flow.edit).id
        flow.update(entry) {
            $0.label = "Trabajo"
            $0.price = "1,2"
        }
        flow.keepEdit(entry)
        #expect(flow.issue == .amount && flow.screen == .edit && flow.sheet.lines.isEmpty)
        flow.ask(.cancelEdit)
        flow.resolve(.cancelEdit, proceed: false)
        flow.update(entry) { $0.price = "12" }
        flow.keepEdit(entry)
        flow.keepEdit(entry)
        #expect(flow.sheet.lines.count == 1 && flow.screen == .lines)
        let revision = flow.sheet.revision
        let id = try #require(flow.sheet.lines.first?.id)
        flow.check(true, revision: revision)
        flow.exclude(id, revision: revision)
        #expect(!flow.canCompare && flow.decision == .remove(id, revision))
        flow.resolve(.remove(id, revision), proceed: false)
        #expect(flow.canCompare && flow.sheet.revision == revision)
        flow.beginEdit(id, revision: flow.sheet.revision)
        let revised = try #require(flow.edit).id
        flow.update(revised) { $0.price = "14" }
        flow.ask(.cancelEdit)
        flow.resolve(.cancelEdit, proceed: true)
        #expect(flow.canCompare && flow.sheet.lines[0].amount?.amountCents == 1200)
        flow.exclude(id, revision: revision)
        flow.resolve(.remove(id, revision), proceed: true)
        #expect(!flow.canCompare && !flow.reviewed && flow.sheet.lines.isEmpty)
        flow.ask(.startOver)
        #expect(flow.screen == .start)
    }

    @Test func aNewDraftReopensEveryCheckButLanguageChangesDoNot() async throws {
        var flow = ChargeReview()
        flow.typePaste("Packing $10\nPACKING $12\nTotal $12")
        flow.beginReading()
        let request = try #require(flow.reading)
        flow.finishReading(await request.run())
        let revision = flow.sheet.revision
        let id = try #require(flow.sheet.lines.first?.id)
        flow.check(true, revision: revision)
        #expect(!flow.canCompare)
        flow.check(true, revision: revision, duplicate: true)
        flow.spanish.toggle()
        #expect(flow.canCompare && flow.words(.credit).contains("Crédito"))
        flow.beginEdit(id, revision: flow.sheet.revision)
        let entry = try #require(flow.edit).id
        flow.update(entry) { $0.price = "11" }
        flow.spanish.toggle()
        #expect(flow.edit?.label == "Packing" && flow.edit?.price == "11")
        flow.keepEdit(entry)
        #expect(!flow.reviewed && !flow.repeats && !flow.canCompare)
        flow.exclude(id, revision: revision)
        #expect(flow.issue == .changed && flow.sheet.audit.left == 0)
        flow.exclude(id, revision: flow.sheet.revision)
        #expect(flow.sheet.audit.left == 1 && flow.sheet.audit.repeated.isEmpty)
        flow.check(true, revision: flow.sheet.revision)
        #expect(flow.canCompare)
        flow.restore(id, revision: flow.sheet.revision)
        #expect(flow.sheet.audit.left == 0 && !flow.reviewed && !flow.repeats)
        flow.ask(.startOver)
        flow.resolve(.startOver, proceed: true)
        #expect(flow.paste == "" && !flow.hasDraft && flow.result == nil)
    }

    @Test func findTheOnlyUnresolvedLineAtTheEndAndRestoreItAfterExclusion() async throws {
        var flow = ChargeReview()
        let many = Array(repeating: "Labor $30 per hour", count: 499)
        flow.typePaste((many + ["Packing $42", "New bid $300"]).joined(separator: "\n"))
        flow.beginReading()
        let request = try #require(flow.reading)
        flow.finishReading(await request.run())
        #expect(flow.page.count == 63 && flow.page.rows.count == 8)
        #expect(flow.sheet.audit.unresolved.count == 1)
        flow.check(true, revision: flow.sheet.revision)
        #expect(!flow.reviewed && !flow.canCompare)
        flow.toggleFlagged()
        let row = try #require(flow.page.rows.first)
        #expect(row.position == 501 && flow.page.focused && flow.page.available == 1)
        flow.exclude(row.id, revision: flow.sheet.revision)
        #expect(!flow.page.focused && flow.sheet.audit.left == 500)
        #expect(flow.selection == row.id && flow.page.rows.last?.id == row.id)
        #expect(flow.page.index == 62 && !flow.page.hasNext && flow.page.rows.last?.line.canRestore == true)
        flow.restore(row.id, revision: flow.sheet.revision)
        flow.toggleFlagged()
        flow.beginEdit(row.id, revision: flow.sheet.revision)
        let entry = try #require(flow.edit).id
        flow.update(entry) {
            $0.role = .total
            $0.price = "45"
        }
        flow.keepEdit(entry)
        #expect(!flow.page.focused && flow.sheet.audit.unresolved.isEmpty)
        #expect(flow.selection == row.id && flow.page.index == 62)
        flow.check(true, revision: flow.sheet.revision)
        flow.compare(flow.sheet.revision)
        #expect(flow.result?.sum?.amountCents == 4200 && flow.result?.difference?.amountCents == 300)
    }
}
