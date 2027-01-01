import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct WeekdayPersistenceTests {
    private let saturday = CalendarDate(year: 2027, month: 4, day: 24)
    private let first = "¿Podemos cambiar la recogida del sábado al domingo?"
    private let second = "We need to shift delivery from Saturday to Tuesday."
    private let privateBuilding = "Fictional reserved elevator"
    private let privateMessage = "PrivateSenderInsideTheOriginal"

    private func pickupReview(_ board: MoveBoard) throws -> MoveTask {
        try #require(board.schedule(today: saturday).first { $0.id == "curb-pickup" })
    }

    private func prepare(_ url: URL) throws -> (UUID, UUID, UUID) {
        let home = try SeattleTestMove(HouseholdStore(path: url.path))
        let elevator = try home.act(.book(.elevatorOrigin, privateBuilding, saturday, saturday))
        let destination = try home.act(.book(.delivery, "Private original appointment", saturday, saturday))
        let check = try pickupReview(home.board)
        try home.act(.task(check.completionKey, done: true))
        try home.act(.task("utilities", done: true))
        try home.act(.task("booking-" + elevator.uuidString, done: true))
        let board = try home.board
        #expect(try pickupReview(board).done)
        let body = "From \(privateMessage)\n\(first)\n\(second)\nGate code: 665431"
        let mail = try IncomingMessage(sharedText: Data(body.utf8))
        let staged = try mail.temporaryCopy()
        for secret in [privateMessage, "665431", "Podemos"] { #expect(staged.range(of: Data(secret.utf8)) == nil) }
        let accepted = try IncomingMessage(temporaryCopy: staged)
        let questions = try #require(accepted.dates(on: board))
        var change = DateChange(board)
        change.use(questions)
        let pickup = try #require(change.questions.first)
        let delivery = try #require(change.questions.last)
        #expect(pickup.line == 2 && delivery.line == 3)
        try change.choose(saturday.shifted(1), for: pickup)
        #expect(throws: MoveInputError.dates) { try change.preview(board) }
        #expect(try home.board.pickup?.earliestOn == saturday)
        try change.choose(saturday.shifted(3), for: delivery)
        let preview = try change.preview(board)
        #expect(preview.conflicts.contains { $0.contains(privateBuilding) })
        #expect(!preview.reply.contains(privateMessage) && !preview.reply.contains(privateBuilding))
        try home.store.saveDates(change, reviewed: preview, context: home.command())
        #expect(throws: MoveInputError.reference) { try home.act(.task(check.completionKey, done: true)) }
        return (home.moveID, elevator, destination)
    }

    private func check(_ db: HouseholdStore, _ ids: (UUID, UUID, UUID)) throws {
        let (move, elevator, prior) = ids
        let board = try #require(try db.moveBoard(id: move))
        #expect(board.move.dateWindow?.earliestOn == saturday)
        #expect(board.pickup?.earliestOn == saturday.shifted(1))
        #expect(board.delivery?.earliestOn == saturday.shifted(3))
        #expect(board.bookings.contains { $0.id == elevator && $0.window.earliestOn == saturday })
        #expect(board.activity.contains { $0.id == prior })
        #expect(!board.bookings.contains { $0.id == prior })
        #expect(board.done.contains("utilities") && board.done.contains("booking-" + elevator.uuidString))
        #expect(try !pickupReview(board).done)
        let anchors = board.entries.flatMap(\.provenance).filter { $0.extractor.task == "date_message" }
        #expect(anchors.count == 2)
        for number in [2, 3] {
            #expect(
                anchors.contains {
                    $0.source.locator?.section?.contains("Line \(number) · You chose the calendar date") == true
                })
        }
        let calendar = MoveCalendar(board: board, today: saturday)
        let text = String(decoding: calendar.export(now: Date(timeIntervalSince1970: 0)), as: UTF8.self)
        #expect(text.contains("DTSTART;VALUE=DATE:20270425") && text.contains("DTSTART;VALUE=DATE:20270427"))
        let events = try JSONEncoder().encode(db.pendingEnvelopes())
        for term in [privateBuilding, privateMessage, "665431", "original appointment", "Podemos", "We need to shift"] {
            #expect(!text.contains(term))
            if term != privateBuilding && term != "original appointment" {
                #expect(events.range(of: Data(term.utf8)) == nil)
            }
        }
    }

    @Test func twoWeekdaysPersistOnTwoCopiesWithoutTheOriginalMessage() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let main = directory.appendingPathComponent("owner.sqlite")
        let ids = try prepare(main)
        let reopened = try HouseholdStore(path: main.path)
        try check(reopened, ids)
        let peer = try HouseholdStore(path: directory.appendingPathComponent("second.sqlite").path)
        let all = try reopened.pendingEnvelopes()
        try peer.append(Array(all.reversed()))
        try peer.append(all)
        try check(peer, ids)
    }
}
