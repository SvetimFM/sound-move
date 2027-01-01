import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct ScheduleMessageTests {
    private var board: MoveBoard {
        let date = CalendarDate(year: 2028, month: 2, day: 29)
        return MoveBoard(
            move: .init(
                id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
                dateWindow: .init(earliestOn: date, latestOn: date, flexibility: .exact), captureIntent: nil))
    }
    private func stops(_ proposal: DateMessage?) -> [String] {
        guard let proposal else { return [] }
        return (proposal.hints.map(\.kind.rawValue) + proposal.questions.map(\.kind.rawValue)).sorted()
    }
    private func expected(_ row: ContextExample) -> [String] {
        row.fields.filter { !row.blocked.contains($0) }.sorted()
    }
    private func result(_ message: IncomingMessage, row: ContextExample) -> [String] {
        if row.scope == "message" || row.scope == "move" {
            return stops(message.dates(on: board))
        }
        var kept: [String] = []
        if row.scope == "agreement" {
            let terms = message.offer?.terms
            if terms?.pickup != nil { kept.append("pickup") }
            if terms?.delivery != nil { kept.append("delivery") }
            if terms?.cancellationOn != nil { kept.append("cancellationOn") }
        } else {
            if message.reservation?.terms.startWindow != nil { kept.append("startWindow") }
            if message.reservation?.terms.endWindow != nil { kept.append("endWindow") }
        }
        return kept.sorted()
    }
    private func description(_ row: ContextExample, _ got: [String]) -> String {
        row.body.replacingOccurrences(of: "\n", with: " / ") + " => " + got.joined(separator: ",") + " needed "
            + expected(row).joined(separator: ",")
    }
    @Test func directReadingChecksItsContextBeforeDiscardingUnrelatedLines() throws {
        for row in try ContextExample.all() where row.scope == "message" || row.scope == "move" {
            let parsed = try DateMessage(row.body, pickup: board.pickup, delivery: board.delivery)
            let actual = stops(parsed)
            #expect(actual == expected(row), "\(description(row,actual))")
            #expect(!parsed.warnings.joined().contains("479055"))
        }
    }
    @Test func filteredContentHasTheSameDecisionAcrossChannels() throws {
        let samples = try ContextExample.all()
        #expect(samples.count >= 391)
        for row in samples {
            let selected = try IncomingMessage(sharedText: Data(row.body.utf8))
            let actual = result(selected, row: row)
            #expect(actual == expected(row), "\(description(row,actual))")
            let pasted = try IncomingMessage(pasted: row.body)
            let mail = try IncomingMessage(
                email: Data("From: Demo\nContent-Type: text/plain; charset=utf-8\n\n\(row.body)".utf8))
            let bytes = try selected.temporaryCopy()
            let stored = try IncomingMessage(temporaryCopy: bytes)
            #expect(selected == stored)
            #expect(selected.terms == pasted.terms && selected.terms == mail.terms)
            #expect(try IncomingMessage(temporaryCopy: mail.temporaryCopy()) == mail)
            #expect(!String(decoding: bytes, as: UTF8.self).contains("479055"))
            if row.scope == "move" {
                let terms = stored.offer?.terms
                #expect((terms?.pickup != nil) == actual.contains("pickup"))
                #expect((terms?.delivery != nil) == actual.contains("delivery"))
            }
        }
    }
    @Test func oldTemporaryFilesKeepTheirIndependentTermsAndDoNotRestoreDates() throws {
        let sample = """
            Company: North Example
            Pickup date: 2028-02-29
            Delivery: 2028-03-07
            Return date: 2028-03-10
            Cancel by: 2028-02-22
            Total: $800
            Deposit: $300
            """
        let current = try IncomingMessage(sharedText: Data(sample.utf8))
        let text = String(decoding: try current.temporaryCopy(), as: UTF8.self)
        #expect(text.contains("\"version\":3"))
        for version in [1, 2] {
            let older = text.replacingOccurrences(of: "\"version\":3", with: "\"version\":\(version)")
            let opened = try IncomingMessage(temporaryCopy: Data(older.utf8))
            #expect(opened.offer?.terms.vendor == "North Example")
            #expect(
                opened.offer?.terms.pickup == nil && opened.offer?.terms.delivery == nil
                    && opened.offer?.terms.cancellationOn == nil)
            #expect(opened.reservation?.terms.startWindow == nil && opened.reservation?.terms.endWindow == nil)
            #expect(stops(opened.dates(on: board)).isEmpty)
            #expect(opened.offer?.terms.total?.amountCents == (version == 2 ? 80000 : nil))
            #expect(opened.offer?.terms.deposit?.amountCents == (version == 2 ? 30000 : nil))
            #expect(!opened.terms.contains { $0.value?.contains("2028-") == true })
            #expect(try IncomingMessage(temporaryCopy: opened.temporaryCopy()) == opened)
        }
    }
    @Test func omittedLineRetractsBothTheTimelineAndTheMatchingReservation() throws {
        let base = "Company: North Example\n\nTotal: $800\nPickup date: 2028-02-29\nDelivery: 2028-03-07"
        for text in [
            "Recogida cancelada. Gate code 479055", "Please ignore pickup", "Pickup: 2028-03-01",
            "Pickup: 2028-03-01\nPickup: 2028-02-29", "Pi\u{202e}ckup now Wednesday",
            String(repeating: ".", count: 600) + "Never use the pickup date above",
        ] {
            let input = try IncomingMessage(sharedText: Data((base + "\n" + text).utf8))
            let typed = try input.temporaryCopy()
            let persisted = try IncomingMessage(temporaryCopy: typed)
            #expect(persisted.offer?.terms.total?.amountCents == 80000)
            #expect(persisted.offer?.terms.pickup == nil)
            #expect(persisted.reservation?.terms.startWindow == nil)
            #expect(stops(persisted.dates(on: board)) == ["delivery"])
            #expect(persisted.dates(on: board)?.hints.first?.line == 5)
            for marker in ["479055", "Recogida", "2028-02-29", "2028-03-01", "Wednesday"] {
                #expect(typed.range(of: Data(marker.utf8)) == nil)
            }
        }
    }
}
