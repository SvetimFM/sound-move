import Foundation
import HomerDomain
import Testing

@testable import HomerData

@Suite struct MoveSummaryTests {
    @Test func aRowCountsOneThingInTheSingular() throws {
        let h = try SeattleTestMove(HouseholdStore())
        #expect(try h.board.summary(for: .movers)?.contains("document") == false)
        for (digit, words) in [("a", "0 offers · 1 document"), ("b", "0 offers · 2 documents")] {
            try h.store.append([try DocumentCommands.recordDocumentReceived(
                householdId: h.householdID, moveId: h.moveID, sha256: String(repeating: digit, count: 64), pageCount: 1,
                byteCount: 10, channel: .fileImport, receivedAt: Date(timeIntervalSince1970: 1_800_000_000), context: h.command())])
            #expect(try h.board.summary(for: .movers) == words)
        }
        let rooms = try h.board.rooms.count
        #expect(try h.board.summary(for: .rooms) == "\(rooms) room\(rooms == 1 ? "" : "s") · 0 inventory lines")
    }
}
