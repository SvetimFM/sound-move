import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct TruckNoteTests {
    private let clock = HLCGenerator()
    private let device = UUID()
    private func cmd() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }

    private func open(_ store: HouseholdStore) throws -> MoveBoard {
        let create = try Commands.createHousehold(context: cmd())
        try store.append(create)
        let plan = try MoveOpening(
            household: create[0].householdId, origin: MoveAddress.locality(city: "Seattle, WA"),
            destination: MoveAddress.locality(city: "Olympia, WA"), date: nil,
            start: .plan(.professional, .shared, .cost), context: cmd())
        try store.saveOpening(plan)
        return try #require(try store.moveBoard(id: plan.id))
    }
    private func review(_ board: MoveBoard) -> TruckCheck {
        var check = TruckCheck(board: board)
        var form = check.input
        form.vehicle = .rented
        form[.truckName] = "Fictional Redwood Van"
        form[.truckRegistration] = "HG-490013"
        form[.truckUnit] = "ZR-75"
        form.changes = [.newPayee, .noCopy]
        _ = check.update(form)
        check.confirmSource(true)
        check.answer(.denied)
        return check
    }
    private func perform(_ store: HouseholdStore, _ board: MoveBoard, _ action: MoveAction) throws -> MoveBoard {
        try store.saveMoveAction(
            action, moveID: board.move.id, householdID: board.move.householdId, context: cmd(), custody: cmd())
        return try #require(try store.moveBoard(id: board.move.id))
    }
    @Test func aSavedTruckNoteIsAvailableAfterAnInterruptedRead() throws {
        let store = try HouseholdStore()
        let board = try open(store)
        let note = try #require(review(board).note(spanish: true))
        let result = try MoveSaveStatus().recording(.visit, write: {
            try store.saveTruckNote(note, context: cmd())
        }, refresh: { throw MoveInputError.reference })
        #expect(result.status.pending == .visit)
        var visible = board
        let status = result.status.reload {
            visible = try #require(try store.helperBoard(id: board.move.id, household: board.move.householdId))
        }
        #expect(status.pending == nil && visible.journal.map(\.id) == [result.value])
        #expect(visible.charges.isEmpty)
    }

    @Test func aConfirmedNoteIsOnePrivateObservationEvenAfterRetryAndRestart() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("check.sqlite").path
        let store = try HouseholdStore(path: path)
        let board = try open(store)
        let before = try store.eventCount()
        let check = review(board)
        let note = try #require(check.note(spanish: true))
        #expect(note.detail.contains("oficina negó"))
        #expect(try store.eventCount() == before)
        let id = try store.saveTruckNote(note, context: cmd())
        let restarted = try HouseholdStore(path: path)
        #expect(try restarted.saveTruckNote(note, context: cmd()) == id)
        #expect(try restarted.eventCount() == before + 1)
        let b = try #require(try restarted.moveBoard(id: board.move.id))
        let entry = try #require(b.journal.first)
        #expect(b.journal.count == 1 && entry.id == id && entry.value.kind == .crew)
        #expect(entry.value.detail == note.detail && entry.value.captureId == nil)
        #expect(b.charges.isEmpty && b.observations.isEmpty && b.stage == board.stage)
        #expect(b.checks.isEmpty && b.carrierChecks.isEmpty && b.offers.isEmpty)
        let bytes = try JSONEncoder().encode(b.entries)
        let file = String(decoding: bytes, as: UTF8.self)
        for raw in ["Redwood", "490013", "ZR-75"] { #expect(!file.contains(raw)) }
        let second = try #require(check.note(spanish: false))
        #expect(throws: MoveInputError.reference) { try restarted.saveTruckNote(second, context: cmd()) }
        let erased = try perform(restarted, b, .delete(id))
        #expect(erased.journal.isEmpty)
        #expect(throws: MoveInputError.reference) { try restarted.saveTruckNote(note, context: cmd()) }
        #expect(try restarted.moveBoard(id: board.move.id)?.journal.isEmpty == true)
    }

    @Test func aLaterOfferSelectionOrIndependentDenialRequiresAnotherLookInsideTheWrite() throws {
        let store = try HouseholdStore()
        let origin = try open(store)
        let noOffer = try #require(review(origin).note(spanish: false))
        let terms = MoveTerms(
            vendor: "Fictional seller", role: .broker, carrier: "Fictional carrier", identifier: "MC-12344",
            quoteType: .binding,
            total: nil, deposit: nil, pickup: nil, delivery: nil, valuation: .unknown, cancellationOn: nil,
            terms: nil, written: true, surveyed: false, cashOnly: false, blankFields: false)
        let offer = try perform(store, origin, .offer(terms, kind: .agreed, baseline: nil, document: nil))
        let id = try #require(offer.offers.first?.id)
        let b = try perform(store, offer, .plan(.professional, .household, .cost, offer: id))
        #expect(throws: MoveInputError.reference) { try store.saveTruckNote(noOffer, context: cmd()) }
        let selected = try #require(review(b).note(spanish: false))
        let changed = try perform(store, b, .check(id, .discrepancy, name: nil, number: nil, subject: .carrier))
        #expect(throws: MoveInputError.reference) { try store.saveTruckNote(selected, context: cmd()) }
        #expect(try store.moveBoard(id: origin.move.id)?.journal.isEmpty == true)
        let updated = review(changed)
        #expect(updated.result.concerns)
        let after = try #require(updated.note(spanish: false))
        try store.saveTruckNote(after, context: cmd())
        let final = try #require(try store.moveBoard(id: origin.move.id))
        #expect(final.journal.count == 1 && final.carrierChecks == changed.carrierChecks)
        #expect(final.selected == b.selected && final.charges == b.charges && final.done == b.done)
        #expect(TruckCheck(board: final).result.concerns)
        let pending = try #require(review(final).note(spanish: false))
        let removal = try store.reviewMoveRemoval(final.move.id, in: final.move.householdId)
        try store.removeMove(removal, context: cmd())
        #expect(throws: MoveInputError.reference) { try store.saveTruckNote(pending, context: cmd()) }
    }
}
