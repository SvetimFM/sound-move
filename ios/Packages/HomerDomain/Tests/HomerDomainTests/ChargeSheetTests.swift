import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

struct ChargeSheetTests {
    @Test func aRereadReplacesOnlyTheLineUnderReview() throws {
        let original = try ChargeSheet.read("Labor $100\nFuel up to $90\nTotal $145\nDeposit $200")
        let id = original.lines[1].id
        #expect(original.audit.unresolved == [id])
        #expect(throws: ChargeIssue(.openLines)) { try original.result() }
        var edit = try original.editing(id)
        #expect(!edit.changed && edit.price.isEmpty && edit.role == .open)
        edit.label = "Corrected fuel"
        edit.role = .charge
        edit.price = "45"
        #expect(edit.changed)
        let corrected = try original.applying(edit)
        let selected = corrected.lines[1]
        #expect(selected.id == id && selected.edited)
        #expect(selected.label == "Corrected fuel" && selected.amount?.amountCents == 4500)
        #expect(selected.source == original.lines[1].source && selected.source?.excerpt == "Fuel up to $90")
        #expect(corrected.lines[0] == original.lines[0] && corrected.lines[3] == original.lines[3])
        #expect(original.lines[1].role == .open && corrected.lines[1].role == .charge)
        #expect(throws: ChargeIssue(.changed)) { try corrected.applying(edit) }
        #expect(throws: ChargeIssue(.changed)) { try ChargeSheet().applying(edit) }
        #expect(throws: ChargeIssue(.changed)) {
            try corrected.compare(revision: original.revision, reviewed: true, repeats: true)
        }
        #expect(throws: ChargeIssue(.changed)) {
            try corrected.changingInclusion(id, revision: original.revision, include: false)
        }
        let first = try corrected.result()
        #expect(first.difference?.amountCents == 0 && first.depositAbove)
        let removed = try corrected.changingInclusion(id, revision: corrected.revision, include: false)
        #expect(removed.audit.left == 1 && removed.lines[1].canRestore)
        #expect(throws: ChargeIssue(.changed)) { try removed.editing(id) }
        #expect(try removed.result().difference?.amountCents == 4500)
        let restored = try removed.changingInclusion(id, revision: removed.revision, include: true)
        #expect(restored.lines[1] == selected)
        #expect(try restored.result() == first)
        #expect(restored.revision != corrected.revision)
        #expect(throws: ChargeIssue(.changed)) {
            try restored.changingInclusion(id, revision: restored.revision, include: true)
        }
    }

    @Test func sameNamedServicesNeedAnIndependentConfirmation() throws {
        let s = try ChargeSheet().appending(.charge, "Stair carry", "45").appending(.charge, "STAIR-carry", "65")
            .appending(.credit, "Stair   carry", "25").appending(.total, "", "85")
        #expect(s.audit.repeated == Set(s.lines.prefix(3).map(\.id)))
        #expect(s.audit.flagged == s.audit.repeated && s.audit.unresolved.isEmpty)
        #expect(throws: ChargeIssue(.confirm)) { try s.compare(revision: s.revision, reviewed: false, repeats: true) }
        #expect(throws: ChargeIssue(.duplicate)) { try s.compare(revision: s.revision, reviewed: true, repeats: false) }
        let answer = try s.result()
        #expect(answer.sum?.amountCents == 8500 && answer.difference?.amountCents == 0)
        let without = try s.changingInclusion(s.lines[1].id, revision: s.revision, include: false)
        #expect(without.audit.included == 2 && without.audit.left == 0 && without.lines.count == 3)
        #expect(try without.result().difference?.amountCents == 6500)
        #expect(throws: ChargeIssue(.changed)) { try without.editing(s.lines[1].id) }
    }

    @Test func twoCopiesOfTheSameDepositAreStillTwoDecisions() throws {
        let s = try ChargeSheet.read("Total $100\nDeposit $15\nDeposit $15\nTotal $110\nLabor $99")
        #expect(s.audit.total == nil && s.audit.deposit == nil)
        #expect(s.audit.competing == Set(s.lines.prefix(4).map(\.id)))
        #expect(throws: ChargeIssue(.openLines)) { try s.result() }
        let a = try s.changingInclusion(s.lines[1].id, revision: s.revision, include: false)
        let b = try a.changingInclusion(s.lines[0].id, revision: a.revision, include: false)
        let answer = try b.result()
        #expect(answer.total?.amountCents == 11000 && answer.deposit?.amountCents == 1500 && answer.left == 2)
        #expect(answer.sum?.amountCents == 9900 && answer.difference?.amountCents == 1100)
        #expect(throws: ChargeIssue(.noPrices)) { try ChargeSheet().result() }
    }

    @Test func anExcludedRateCanBeReplacedAfterCheckingTheActualFullPrice() throws {
        let original = try ChargeSheet.read("Labor $65 per hour\nTotal $130")
        #expect(original.lines.first?.role == .omit)
        var change = try original.editing(original.lines[0].id)
        #expect(change.role == .open && change.price.isEmpty)
        change.label = "Labor"
        change.role = .charge
        change.price = "130"
        let corrected = try original.applying(change)
        #expect(corrected.lines[0].source?.note == .rate)
        #expect(corrected.audit.included == 1 && corrected.audit.left == 0)
        #expect(try corrected.result().difference?.amountCents == 0)
    }

    @Test func practiceHasTheSameMismatchInEachLanguage() throws {
        let english = try ChargeSheet.practice(spanish: false)
        let spanish = try ChargeSheet.practice(spanish: true)
        let result = try english.result()
        #expect(result.example && spanish.example && english.lines != spanish.lines)
        #expect(try spanish.result() == result)
        #expect(result.sum?.amountCents == 494500 && result.difference?.amountCents == -9500)
        #expect(result.deposit?.amountCents == 20000 && result.total?.amountCents == 485000)
        #expect(result.question == .gapQuestion)
    }
}
