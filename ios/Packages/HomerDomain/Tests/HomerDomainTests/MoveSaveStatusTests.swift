import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct MoveSaveStatusTests {
    private enum Interrupt: Error { case failedWrite, failedRead }

    @Test func aWriteErrorPreventsAnyApparentReceipt() {
        var steps: [String] = []
        let original = MoveSaveStatus()
        #expect(throws: Interrupt.failedWrite) {
            try original.recording(
                .payment,
                write: { () throws -> UUID in
                    steps.append("attempt")
                    throw Interrupt.failedWrite
                }, refresh: { steps.append("read") })
        }
        #expect(steps == ["attempt"] && original.pending == nil && original.detail == nil)
    }

    @Test(arguments: MoveSaveStatus.Change.allCases)
    func interruptedReadsRetainOnlyTheChangeKindAndCannotResubmit(_ change: MoveSaveStatus.Change) throws {
        let id = UUID()
        var writes = 0
        var reads = 0
        let result = try MoveSaveStatus().recording(
            change,
            write: {
                writes += 1
                return id
            },
            refresh: {
                reads += 1
                throw Interrupt.failedRead
            })
        var status = result.status
        #expect(id == result.value && status.pending == change && !status.triedAgain)
        #expect(writes == 1 && reads == 1)
        let prompt = try #require(status.detail)
        #expect(prompt.contains("saved") && !prompt.contains(id.uuidString))
        #expect(!prompt.contains("Interrupt") && !prompt.contains("sync"))
        for _ in 1...3 {
            let waiting = status
            #expect(throws: MoveSaveStatus.Waiting.self) {
                try waiting.recording(.payment, write: { writes += 1 }, refresh: { reads += 1 })
            }
            status = status.reload {
                reads += 1
                throw Interrupt.failedRead
            }
            #expect(status.pending == change && status.triedAgain && status.detail != prompt)
        }
        #expect(writes == 1 && reads == 4)
        status = status.reload { reads += 1 }
        #expect(status == MoveSaveStatus() && reads == 5 && writes == 1)
        _ = status.reload { reads += 1 }
        #expect(reads == 5)
        let later = try status.recording(.payment, write: { writes += 1 }, refresh: { reads += 1 })
        #expect(writes == 2 && reads == 6 && later.status == MoveSaveStatus())
    }

    @Test func theKindsOfMoneyNeverBorrowEachOthersDescriptions() throws {
        typealias Change = MoveSaveStatus.Change
        var titles = Set<String>()
        for (kind, intended) in [
            (MoveMoneyRecordedKind.payment, Change.payment), (.refund, .refund),
            (.expense, .expense), (.extraRequested, .request),
        ] {
            let action = MoveAction.money(kind, .init(amountCents: 42582, currency: "USD"), reason: "Private reason")
            let change = Change(action)
            let status = MoveSaveStatus.afterSaving(change) { throw Interrupt.failedRead }
            #expect(change == intended)
            let detail = try #require(status.detail)
            #expect(detail.contains("ledger"))
            let shown = change.title + detail
            #expect(!shown.contains("425") && !shown.contains("Private"))
            titles.insert(change.title)
        }
        #expect(titles.count == 4)
        let unknown = Change(
            .money(.unrecognized("Private"), .init(amountCents: 4, currency: "USD"), reason: "Unknown"))
        #expect(unknown == .other && !unknown.title.contains("Private"))
    }

    @Test func theNoticeNeverContainsThePayload() {
        typealias Change = MoveSaveStatus.Change
        #expect(Change(.issue(UUID(), .open, remedy: "Private", amount: nil)) == .issue)
        #expect(Change(.journal(.crew, "Private note", capture: nil)) == .visit)
        #expect(Change(.task("Private", done: true)) == .reminder)
        #expect(Change(.delete(UUID())) == .removal)
        #expect(Change(.stage(.delivery)) == .other)
        for change in Change.allCases {
            #expect(!change.title.contains("Private") && !change.title.isEmpty)
        }
    }
}
