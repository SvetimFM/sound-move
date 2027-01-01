import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

@Suite struct SeattleBookingChecksTests {
    private typealias Output = RentalReservationExtraction

    private let arrival = CalendarDate(year: 2027, month: 6, day: 17)
    private let run = UUID()
    private let raw = DocumentText(text: SpanNormalization.joinPages([
        "Penske Truck Rental confirmation\nService type: truck\nVehicle: 15 ft truck\nPickup: Seattle, WA\nReturn: Bellevue, WA\nPickup date: June 17, 2027\nReturn: 2027-06-20\nProtection plan: Coverage declined",
        "3 movers for 4 hours\nReservation id: TEST42812\nRental total charges: USD 85.25"
    ]), pageCount: 2)

    private func reply(wrong: Bool = false, outcome: GatewayAttemptOutcome = .valid,
                       checked: Bool = true, version: String = "1") -> ExtractRentalReservationResponse {
        let lines = SpanNormalization.splitPages(raw.text).flatMap { $0.text.components(separatedBy: "\n") }
        var checks: [FactSpanCheck] = []
        func cite(_ field: String, _ index: Int, page: Int? = nil) -> Span {
            let span = Span(page: page ?? (index >= 8 ? 2 : 1), quote: lines[index])
            checks.append(.init(factPath: field, page: span.page, quote: span.quote, verified: checked, reason: nil))
            return span
        }
        let start = wrong ? arrival.shifted(1) : arrival
        let end = arrival.shifted(3)
        let output = Output(
            vendor: .init(value: "Penske Truck Rental", span: cite("vendor", 0, page: wrong ? 2 : 1)),
            kind: .init(value: wrong ? .labor : .truck, span: cite("kind", 1)),
            equipment: .init(value: wrong ? "26 ft truck" : "15 ft truck", span: cite("equipment", 2)),
            fromCity: .init(value: wrong ? "Bellevue" : "Seattle", span: cite("fromCity", wrong ? 4 : 3)),
            toCity: .init(value: wrong ? "Seattle" : "Bellevue", span: cite("toCity", wrong ? 3 : 4)),
            startWindow: .init(value: .init(earliestOn: start, latestOn: start, flexibility: .exact), span: cite("startWindow", 5)),
            endWindow: .init(value: .init(earliestOn: end, latestOn: end, flexibility: wrong ? .flexible : .exact), span: cite("endWindow", 6)),
            coverage: .init(value: wrong ? "Coverage" : "Coverage declined", span: cite("coverage", 7)),
            hours: .init(value: wrong ? 3 : 4, span: cite("hours", 8)),
            workers: .init(value: wrong ? 4 : 3, span: cite("workers", 8)),
            total: .init(value: Money(amountCents: wrong ? 8500 : 8525, currency: "USD"), span: cite("total", 10))
        )
        return .init(output: output, verification: .init(spans: checks, arithmetic: [], dates: []),
                     attempts: [.init(task: "extract_rental_reservation", taskVersion: version, adapter: "fake", model: "example",
                                      inputTokens: 1, outputTokens: 1, costMicroUsd: 0, latencyMs: 5, outcome: outcome)])
    }

    @Test func pageLineAndValueMustIndependentlyMatchEveryField() throws {
        let visible = try ReservationDocument(raw)
        let checks = try ReservationVerification(original: visible, sent: visible, response: reply(), runID: run)
        #expect(Set(checks.verified.map(\.hint.anchor.field)) == Set(ReservationField.allCases))
        let invalid = try ReservationVerification(original: visible, sent: visible, response: reply(wrong: true), runID: run)
        #expect(invalid.verified.isEmpty)
        let combined = try ReservationReading(pdf: raw, sent: visible, response: reply(), runID: run)
        #expect(combined.hasOnlineFields)
        let t = combined.terms
        #expect(t.vendor == "Penske Truck Rental" && t.fromCity == "Seattle" && t.toCity == "Bellevue")
        #expect(t.workers == 3 && t.hours == 4 && t.total?.amountCents == 8_525)
        #expect(t.coverage == "Coverage declined" && t.equipment == "15 ft truck")
        #expect(t.startWindow?.earliestOn == arrival && t.endWindow?.earliestOn == arrival.shifted(3))
        let anchors = combined.anchors(for: t)
        #expect(anchors.count == 11)
        #expect(anchors.first(where: { $0.field == .vendor })?.model?.runID == run)
        #expect(anchors.first(where: { $0.field == .total })?.line == 3)
        #expect(anchors.first(where: { $0.field == .coverage })?.model == nil)
        #expect(anchors.first(where: { $0.field == .kind })?.model == nil)
        #expect(combined.unresolved.isEmpty)
    }

    @Test func aChangeOutsideTheTextLayerSurvivesTheSelectedBookingReply() throws {
        let selected = try ReservationDocument(raw)
        let pages = SpanNormalization.splitPages(raw.text, preservingEdges: true)
        for version in ["1", "2"] {
            let answer = reply(version: version)
            let complete = [1: pages[0].text, 2: pages[1].text]
            let ok = try ReservationReading(pdf: raw, sent: selected, response: answer, runID: run,
                                            rendered: .init(source: raw, recognized: complete))
            #expect(ok.terms.startWindow?.earliestOn == arrival)
            #expect(ok.terms.endWindow?.latestOn == arrival.shifted(3))
            for (field,line) in [(ReservationField.startWindow, "Recogida cancelada. Gate code 479055"),
                                  (.endWindow, "New return date 2027-06-19. Gate code 479055")] {
                let obstructed = [1: pages[0].text, 2: pages[1].text + "\n" + line]
                let read = try ReservationReading(pdf: raw, sent: selected, response: answer, runID: run,
                                                  rendered: .init(source: raw, recognized: obstructed))
                #expect(read.unresolved == [field])
                #expect((read.terms.startWindow == nil) == (field == .startWindow))
                #expect((read.terms.endWindow == nil) == (field == .endWindow))
                #expect(read.dateIssues.first?.check == .image(2))
                #expect(!read.anchors(for: ok.terms).contains { $0.field == field })
                #expect(read.terms.workers == 3 && read.terms.hours == 4 && read.terms.total?.amountCents == 8525)
                #expect(!read.hints.contains { $0.excerpt.contains("479055") })
                #expect(!selected.documentText.text.contains("479055"))
            }
            let partial = try ReservationReading(pdf: raw, sent: selected, response: answer, runID: run,
                                                 rendered: .init(source: raw, recognized: [1: pages[0].text]))
            #expect(partial.terms.startWindow == nil && partial.terms.endWindow == nil && partial.terms.total == nil)
            #expect(partial.hasOnlineFields && partial.terms.workers == 3)
            #expect(partial.dateIssues.allSatisfy { $0.check == .incomplete })
        }
    }

    @Test func anUnsentRescheduleCanWithdrawAVerifiedRentalDate() throws {
        let selected = try ReservationDocument(raw)
        for (field, line) in [(ReservationField.startWindow, "Recogida cancelada. Gate code 479055"),
                              (.endWindow, "New return date 2027-06-19. Gate code 479055")] {
            let changed = DocumentText(text: raw.text + "\n" + line, pageCount: 2)
            let visible = try ReservationDocument(changed)
            #expect(visible.lines == selected.lines)
            for version in ["1", "2"] {
                let answer = reply(version: version)
                let checks = try ReservationVerification(original: visible, sent: selected, response: answer, runID: run)
                #expect(checks.verified.contains { $0.hint.anchor.field == field })
                let read = try ReservationReading(pdf: changed, sent: selected, response: answer, runID: run)
                #expect(read.unresolved.contains(field))
                #expect((read.terms.startWindow == nil) == (field == .startWindow))
                #expect((read.terms.endWindow == nil) == (field == .endWindow))
                #expect(read.dateIssues.first?.other?.page == 2 && read.dateIssues.first?.other?.line == 4)
                #expect(!read.anchors(for: read.terms).contains { $0.field == field })
                #expect(read.terms.total?.amountCents == 8525)
                #expect(!read.hints.contains { $0.excerpt.contains("479055") })
            }
        }
    }

    @Test func anUnsentLineCannotBeSuppliedByACompromisedOrStaleReply() throws {
        let visible = try ReservationDocument(raw)
        let partial = try visible.selecting(Set(visible.lines.filter { $0.id.page == 1 }.map(\.id)))
        let reviewed = try ReservationReading(pdf: raw, sent: partial, response: reply(), runID: run)
        #expect(reviewed.terms.hours == nil && reviewed.terms.workers == nil && reviewed.terms.total == nil)
        #expect(reviewed.terms.vendor == "Penske Truck Rental")
        let other = DocumentText(text: raw.text.replacingOccurrences(of: "Seattle", with: "Portland"), pageCount: 2)
        #expect(throws: ReservationDocumentError.stale) { try ReservationReading(pdf: other, sent: partial, response: reply(), runID: run) }
    }

    @Test func aFilteredBookingStillRequiresTheExactReviewedLinesOnBothVersions() throws {
        let sent = try ReservationDocument(raw)
        for version in ["1", "2"] {
            let review = try ReservationReading(pdf: raw, sent: sent, response: reply(version: version), runID: run)
            #expect(review.hasOnlineFields)
            let anchors = review.anchors(for: review.terms).compactMap(\.model)
            #expect(!anchors.isEmpty && anchors.allSatisfy { $0.version == version })
        }
    }

    @Test func aFailedCheckOrUnknownTaskVersionFallsBackToDeterministicLabels() throws {
        let sent = try ReservationDocument(raw)
        let local = try ReservationReading(pdf: raw)
        for response in [reply(outcome: .failed), reply(outcome: .inconsistent), reply(checked: false), reply(version: "200")] {
            let reviewed = try ReservationReading(pdf: raw, sent: sent, response: response, runID: run)
            #expect(!reviewed.hasOnlineFields)
            #expect(reviewed.terms == local.terms)
        }
    }

    @Test func aVerifiedPriceDoesNotOverrideAnUnsentClauseOrAChangeVisibleOnlyOnThePaper() throws {
        let selected = try ReservationDocument(raw)
        let full = SpanNormalization.splitPages(raw.text)
        var images = Dictionary(uniqueKeysWithValues: full.map { ($0.page, $0.text) })
        let plain = AgreementPriceScan(source: raw, recognized: images)
        let ok = try ReservationReading(pdf: raw, sent: selected, response: reply(), runID: run, rendered: plain)
        #expect(ok.terms.total?.amountCents == 8_525)
        let goodAnchor = try #require(ok.anchors(for: ok.terms).first { $0.field == .total })
        #expect(goodAnchor.model?.runID == run && goodAnchor.line == 3 && goodAnchor.page == 2)
        for version in ["1", "2"] {
            let response = reply(version: version)
            for line in ["El precio cambió a $150", "New quote $248", "To\u{200B}tal $52.60", "Total no longer valid"] {
                // This line is seen locally before the request filter. The response
                // can correctly identify every byte of the selected price.
                let pdf = DocumentText(text: raw.text + "\n" + line, pageCount: 2)
                let visible = try ReservationDocument(pdf)
                #expect(visible.lines == selected.lines)
                let online = try ReservationVerification(original: visible, sent: selected, response: response, runID: run)
                #expect(online.verified.contains { $0.hint.anchor.field == .total })
                let textOnly = try ReservationReading(
                    pdf: pdf, sent: selected, response: response, runID: run,
                    rendered: .init(source: pdf, recognized: images))
                #expect(textOnly.priceIssues.first?.page == 2 && textOnly.priceIssues.first?.line == 4)
                images[1] = full[0].text + "\n" + line
                let visibleOnly = try ReservationReading(
                    pdf: raw, sent: selected, response: response, runID: run,
                    rendered: .init(source: raw, recognized: images))
                images[1] = full[0].text
                #expect(visibleOnly.priceIssues.first?.page == 1 && visibleOnly.priceIssues.first?.line == nil)
                for review in [textOnly, visibleOnly] {
                    #expect(review.terms.total == nil && review.unresolved == [.total])
                    #expect(review.terms.workers == 3 && review.terms.hours == 4 && review.hasOnlineFields)
                    #expect(!review.anchors(for: ok.terms).contains { $0.field == .total })
                    #expect(!review.hints.contains { $0.anchor.field == .total && $0.used })
                }
            }
        }
    }

    @Test func leavingOutAnotherPriceDoesNotMakeTheSelectedOneUncontested() throws {
        let more = DocumentText(text: raw.text + "\nEstimated total: USD 600", pageCount: 2)
        let visible = try ReservationDocument(more)
        let originalRows = try visible.selecting(Set(visible.lines.dropLast().map(\.id)))
        let reviewed = try ReservationReading(pdf: more, sent: originalRows, response: reply(), runID: run)
        #expect(reviewed.terms.total == nil)
        #expect(reviewed.terms.workers == 3)
    }
}
