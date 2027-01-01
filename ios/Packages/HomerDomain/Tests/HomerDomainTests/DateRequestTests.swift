import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct DateRequestTests {
    private struct Request: Decodable {
        let kind: String
        let text: String
        let prior: String?
        let choices: [String]
        let requested: String?
        let inferred: Bool
    }
    private func examples() throws -> [Request] {
        try VectorFixtures.decode([Request].self, fromVector: "date-requests.json")
    }
    private func day(_ text: String) throws -> DateWindow {
        try #require(OfferReading.labeledWindow(text, single: true))
    }
    @Test func askForCalendarDatesBeforeUsingAWeekday() throws {
        let rows = try examples()
        #expect(rows.count >= 90)
        for row in rows {
            let earlier = try row.prior.map(day)
            let result = try DateMessage(
                row.text, pickup: row.kind == "pickup" ? earlier : nil, delivery: row.kind == "delivery" ? earlier : nil
            )
            let dates =
                result.hints.map { $0.window.earliestOn.description }
                + result.questions.flatMap { $0.choices.map(\.description) }
            #expect(dates == row.choices, "\(row.text)")
            #expect(result.questions.first?.requested == row.requested, "\(row.text)")
            #expect((result.hints.first?.inferredYear ?? false) == row.inferred, "\(row.text)")
            if !row.choices.isEmpty {
                #expect((result.hints.first?.kind ?? result.questions.first?.kind)?.rawValue == row.kind, "\(row.text)")
                #expect(result.warnings.isEmpty, "\(row.text)")
            }
        }
    }

    @Test func supportedSuggestionsRoundTripThroughFilteredMessages() throws {
        for row in try examples() where !row.choices.isEmpty {
            let earlier = try row.prior.map(day)
            let text = "Hello\n" + row.text
            let incoming = try IncomingMessage(sharedText: Data(text.utf8))
            let reopened = try IncomingMessage(temporaryCopy: incoming.temporaryCopy())
            let field = reopened.terms.compactMap(\.dateLine).first
            #expect(field != nil, "\(row.text)")
            let result = try DateMessage(
                field ?? "", pickup: row.kind == "pickup" ? earlier : nil,
                delivery: row.kind == "delivery" ? earlier : nil)
            let dates =
                result.hints.map { $0.window.earliestOn.description }
                + result.questions.flatMap { $0.choices.map(\.description) }
            #expect(dates == row.choices, "\(row.text)")
            #expect(result.questions.first?.requested == row.requested, "\(row.text)")
        }
    }

    @Test func olderDayMustBeUnambiguousAndBelongToThisPlan() throws {
        let day = try day("2028-02-29")
        let prior = day.earliestOn
        let other = DateWindow(earliestOn: prior.shifted(1), latestOn: prior.shifted(1), flexibility: .exact)
        let flexible = DateWindow(earliestOn: prior, latestOn: prior, flexibility: .flexible)
        let previous = MoveProjection(
            id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: other,
            captureIntent: nil)
        let board = MoveBoard(move: previous)
        for text in [
            "Pickup March 2", "Please change pickup from Feb 29 to Mar 2, 2028", "Recogida el 2 de marzo",
            "Shift pickup from Tuesday to Wednesday", "Pickup 2028-03-02 instead of 2028-02-29",
        ] {
            let invalid = try DateMessage(text, pickup: flexible, delivery: nil)
            #expect(invalid.hints.isEmpty && invalid.questions.isEmpty, "\(text)")
            let valid = try DateMessage(text, pickup: day, delivery: nil)
            #expect(!valid.hints.isEmpty || !valid.questions.isEmpty, "\(text)")
            var edit = DateChange(board)
            edit.use(valid)
            #expect(edit.pickup == nil && edit.questions.isEmpty)
        }
    }
}
