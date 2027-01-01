import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

@Suite struct SeattleReservationTests {
    private let original = """
    Company: U-Haul
    Rental type: Truck
    Equipment: 15 ft
    Pickup city: Seattle
    Return city: Bellevue
    Pickup date: 04/24/2027
    Return date: 04/25/2027
    Coverage: Safemove Plus
    Total: USD 155.25
    A private memo to keep out of the event
    """
    private let day = CalendarDate(year: 2027, month: 4, day: 24)

    @Test func PDFReviewAndRescheduleKeepSourcesAndOldTermsWithoutDoubleCounting() async throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.act(.plan(.rental, .household, .timing, offer: nil))
        let bytes = TextPDFRenderer.render(title: "Confirmation", bodyText: original)
        let doc = try DocumentCommands.recordDocumentReceived(householdId: h.householdID, moveId: h.moveID,
            sha256: DocumentBlobStore.sha256Hex(bytes), pageCount: 1, byteCount: bytes.count, channel: .fileImport,
            receivedAt: Date(), context: h.command())
        try h.store.append([doc])
        let parsed = try await LocalAgreementReview.readReservation(bytes)
        let terms = parsed.terms
        #expect(terms.kind == .truck && terms.total?.amountCents == 15525)
        #expect(terms.fromCity == "Seattle" && terms.toCity == "Bellevue")
        #expect(terms.startWindow?.earliestOn == day && terms.endWindow?.earliestOn == day.shifted(1))
        #expect(CoverageProduct.identify(terms) == .safeMovePlus)
        let anchors = parsed.anchors(for: terms)
        #expect(anchors.count == 9 && parsed.unresolved.isEmpty)
        #expect(throws: MoveInputError.reference) {
            try h.act(.reservation(terms, supersedes: nil, document: nil, anchors: anchors))
        }
        let id = try h.act(.reservation(terms, supersedes: nil, document: doc.streamId, anchors: anchors))
        let record = try #require(try h.store.envelopes(streamId: id).first)
        let sources = record.provenance.filter { $0.source.kind == .document }
        #expect(sources.count == 9)
        #expect(sources.allSatisfy { $0.source.locator?.page == 1 && $0.source.locator?.quote == nil })
        let serialized = try HomerJSON.encoder.encode(record)
        #expect(!String(decoding: serialized, as: UTF8.self).contains("private memo"))
        #expect(try !h.store.allowsDocumentNetwork(householdID: h.householdID, documentID: doc.streamId))
        let first = try h.board
        #expect(first.reservationConflicts.isEmpty && first.coveragePrompt?.destination == .transport)
        let reminders = first.schedule(today: day).filter { $0.id.hasPrefix("reservation-") }
        #expect(reminders.count == 3 && reminders.allSatisfy { $0.destination == .transport })
        let privateFile = MoveCalendar(board: first, today: day).export(now: Date())
        #expect(!String(decoding: privateFile, as: UTF8.self).contains("U-Haul"))
        let detailed = MoveCalendar(board: first, today: day, includeLabels: true).export(now: Date())
        #expect(String(decoding: detailed, as: UTF8.self).contains("U-Haul"))
        try h.act(.task("reservation-review-" + id.uuidString, done: true))
        #expect(try h.board.coveragePrompt == nil)
        let update = try ReservationReading(pasted: original.replacingOccurrences(of: "04/24/2027", with: "04/25/2027")
            .replacingOccurrences(of: "USD 155.25", with: "$208.00"))
        let changed = update.terms
        #expect(parsed.anchors(for: changed).count == 7)
        #expect(changed.changes(from: terms).map(\.field) == [terms.kind.startLabel, "Total"])
        let other = try h.act(.reservation(changed, supersedes: id, document: nil, anchors: update.anchors(for: changed)))
        let b = try h.board
        let current = try #require(b.reservations.first)
        #expect(b.reservations.count == 1 && current.id == other)
        #expect(b.earlierReservations(current).first?.value.terms == terms)
        #expect(b.schedule(today: day).allSatisfy { !$0.id.contains(id.uuidString) })
        #expect(b.coveragePrompt != nil && b.prompts(now: Date()).count <= 3)
        #expect(b.reservationConflicts.contains { $0.contains("after loading") })
        #expect(b.pickup?.earliestOn == day)
        #expect(throws: MoveInputError.reference) { try h.act(.reservation(terms, supersedes: id, document: nil)) }
        let otherStore = try HouseholdStore()
        try otherStore.append(Array(h.store.pendingEnvelopes().reversed()))
        let otherBoard = try #require(try otherStore.moveBoard(id: h.moveID))
        #expect(otherBoard.reservations == b.reservations)
        #expect(otherBoard.schedule(today: day) == b.schedule(today: day))
        try h.act(.delete(other))
        #expect(try h.board.reservations.first?.id == id)
    }

    @Test func inMemoryLineSelectionDoesNotGrantPermissionOrSaveAProposalAsTerms() async throws {
        let h = try SeattleTestMove(HouseholdStore())
        let pdf = TextPDFRenderer.render(title: "Moving Help booking", bodyText: """
        Service: loading
        3 movers for 4 hours
        Pickup city: Seattle
        Address: 124 Example Street
        Gate code: 5541
        Total: $392
        """)
        let digest = DocumentBlobStore.sha256Hex(pdf)
        let document = try DocumentCommands.recordDocumentReceived(householdId: h.householdID, moveId: h.moveID,
            sha256: digest, pageCount: 1, byteCount: pdf.count, channel: .fileImport, receivedAt: Date(), context: h.command())
        try h.store.append([document])
        await #expect(throws: ReservationDocumentError.stale) {
            try await BookingReview.prepare(pdf, expectedSHA256: String(repeating: "0", count: 64))
        }
        // Exercise the real render and selected-line check with a controlled
        // reading of the price, independent of host Vision availability.
        let review = try await BookingReview.prepare(pdf, expectedSHA256: digest) { page, image, _ in
            #expect(page == 1 && image.width > 0)
            return "Total: $392"
        }
        let options = try #require(review.available?.lines)
        let choice = try review.selecting(Set(options.filter { !$0.text.contains("Total") }.map(\.id)))
        #expect(!choice.documentText.text.contains("5541"))
        #expect(!choice.documentText.text.contains("Example"))
        #expect(!choice.documentText.text.contains("392"))
        // Deliberately include the four private digits in an unrelated run ID.
        let run = try #require(UUID(uuidString: "F57BB686-5541-4A78-8AEB-D9E4091FB038"))
        let result = try await review.checked(choice.demoResponse(), sent: choice, runID: run)
        #expect(result.terms.workers == 3 && result.terms.hours == 4)
        #expect(result.terms.total?.amountCents == 39200)
        #expect(try h.board.reservations.isEmpty)
        #expect(try !h.store.allowsDocumentNetwork(householdID: h.householdID, documentID: document.streamId))
        let proposed = result.terms
        let confirmed = ReservationTerms(vendor: "Fictional crew", kind: .labor, equipment: nil, fromCity: proposed.fromCity,
            toCity: nil, startWindow: nil, endWindow: nil, coverage: nil, hours: 5, workers: 3, total: proposed.total)
        let anchors = result.anchors(for: confirmed)
        #expect(!anchors.contains { $0.field == .hours || $0.field == .vendor })
        #expect(anchors.first(where: { $0.field == .workers })?.model?.runID == run)
        let id = try h.act(.reservation(confirmed, supersedes: nil, document: document.streamId, anchors: anchors))
        let record = try #require(try h.store.envelopes(streamId: id).first)
        let model = record.provenance.filter { $0.extractor.kind == .model }
        #expect(model.count == 1 && model.first?.extractor.task == "extract_rental_reservation")
        #expect(model.first?.extractor.runId == run && model.first?.source.locator?.page == 1)
        #expect(model.first?.source.locator?.section?.contains("workers") == true)
        #expect(model.first?.source.locator?.quote == nil && record.actor.kind == .user)
        let exposed = try reviewFields(containing: "5541", in: record, references: [h.moveID, document.streamId, run])
        #expect(exposed.isEmpty)
        #expect(try reviewFields(containing: "Fictional crew", in: record, references: []).contains("event.terms.vendor"))
        #expect(try h.board.reservations.first?.value.terms.hours == 5)
    }

    @Test func laborHasHoursAndCrewButNoInventedTotal() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let result = try ReservationReading(pasted: """
        Vendor: Moving Help
        Service: Labor
        Service date: 2027-04-24
        Service city: Federal Way
        Crew size: 2
        Booked hours: 2.5
        Hourly rate: $100
        Coverage: Safeload
        """)
        let t = result.terms
        #expect(t.kind == .labor && t.hours == 2.5 && t.workers == 2 && t.total == nil)
        #expect(t.fromCity == "Federal Way" && t.costQuestions.contains { $0.contains("total") })
        _ = try h.act(.reservation(t, supersedes: nil, document: nil, anchors: result.anchors(for: t)))
        let b = try h.board
        #expect(b.reservationConflicts.isEmpty)
        #expect(b.schedule(today: day).filter { $0.id.hasPrefix("reservation-") }.count == 2)
        #expect(CoverageProduct.identify(t) == .safeLoad)
    }

    @Test func contradictoryUnknownAndUnusableFieldsCannotMasqueradeAsPromises() throws {
        let r = try ReservationReading(pasted: """
        Vendor: PODS
        Equipment Type: Container
        Container size: 12 ft
        Pickup city: 111 Example Rd Seattle WA
        To city: Main Street
        Coverage: CPO
        Coverage: COO
        Total: $100
        Total: $210
        Labor hours: 2 to 3
        Helpers: 2.5
        Start window: 2/29/2027
        Service description: Entry code 2356
        """)
        let v = r.terms
        #expect(v.kind == .container && v.equipment == nil && v.total == nil && v.hours == nil && v.workers == nil)
        #expect(v.fromCity == nil && v.toCity == nil && v.startWindow == nil && v.coverage == nil)
        #expect(Set(r.unresolved) == [.equipment,.fromCity,.toCity,.coverage,.total,.hours,.workers,.startWindow])
        #expect(!r.hints.contains { $0.excerpt.contains("2356") || $0.excerpt.contains("111 Example") })
        #expect(throws: MoveInputError.required) { try ReservationReading(pasted: "  ") }
        #expect(throws: ReservationInputError.city) { try ReservationInput.city("100 Oak Ave") }
        #expect(throws: ReservationInputError.hours) { try ReservationInput.hours("3.555") }
        #expect(throws: ReservationInputError.workers) { try ReservationInput.workers("999") }
        let h = try SeattleTestMove(HouseholdStore())
        let late = try ReservationReading(pasted: original.replacingOccurrences(of: "04/24/2027", with: "04/26/2027"))
        #expect(throws: MoveInputError.dates) { try h.act(.reservation(late.terms, supersedes: nil, document: nil)) }
        let empty = try ReservationReading(pasted: "Booking confirmation without readable fields")
        #expect(empty.hints.isEmpty && empty.terms.vendor.isEmpty)
        #expect(throws: MoveInputError.required) { try h.act(.reservation(empty.terms, supersedes: nil, document: nil)) }
    }

    @Test func concurrentRevisionsDoNotHideEachOther() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let base = try ReservationReading(pasted: original).terms
        let id = try h.act(.reservation(base, supersedes: nil, document: nil))
        let board = try h.board
        let a = try board.record(.reservation(base, supersedes: id, document: nil), context: h.command())
        let b = try board.record(.reservation(base, supersedes: id, document: nil), context: h.command())
        try h.store.append([b,a])
        let both = try h.board
        #expect(both.reservations.count == 2 && both.reservationConflicts.first?.contains("Two updates") == true)
        #expect(both.prompts(now: Date()).count <= 3)
    }
}
