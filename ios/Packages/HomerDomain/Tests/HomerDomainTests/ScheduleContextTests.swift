import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

struct ContextExample: Decodable, Sendable {
    let scope: String, body: String
    let fields: [String], blocked: [String]
    let line: Int?
    static func all() throws -> [Self] {
        try VectorFixtures.decode([Self].self, fromVector: "schedule-context.json")
    }
}

@Suite struct ScheduleContextTests {
    private func check(_ result: OfferReading, _ item: ContextExample) {
        let actual = result.terms
        let recognized = [
            "pickup": actual.pickup != nil, "delivery": actual.delivery != nil,
            "cancellationOn": actual.cancellationOn != nil,
        ]
        let anchors = Set(result.anchors(for: actual).compactMap { $0.field.scheduleField?.rawValue })
        for field in item.fields {
            let use = !item.blocked.contains(field)
            #expect(recognized[field] == use, "\(item.body) \(field)")
            #expect(anchors.contains(field) == use, "\(item.body) \(field)")
        }
        #expect(result.dateIssues.map(\.field.rawValue) == item.blocked, "\(item.body)")
        for issue in result.dateIssues {
            #expect(issue.other?.line == item.line && !issue.limited)
            #expect(!issue.explanation.contains("479055"))
        }
    }

    @Test func aLineCanOnlyRemoveTheAffectedProposal() throws {
        let items = try ContextExample.all().filter { $0.scope == "move" || $0.scope == "agreement" }
        #expect(items.count >= 293)
        for item in items {
            try check(OfferReading(pasted: item.body), item)
            let pdf = DocumentText(text: SpanNormalization.joinPages([item.body]), pageCount: 1)
            try check(OfferReading(pdf: pdf), item)
        }
    }
    @Test func truckReturnAndStartCannotBeSilentlySuperseded() throws {
        let items = try ContextExample.all().filter { $0.scope == "reservation" }
        #expect(items.count >= 57)
        for item in items {
            let reading = try ReservationReading(pasted: item.body)
            for key in item.fields {
                let actual = key == "startWindow" ? reading.terms.startWindow : reading.terms.endWindow
                let expected = !item.blocked.contains(key)
                #expect((actual != nil) == expected, "\(item.body) \(key)")
                let whereRead = reading.anchors(for: reading.terms).compactMap { $0.field.scheduleField?.rawValue }
                #expect(whereRead.contains(key) == expected, "\(item.body) \(key)")
            }
            #expect(reading.dateIssues.map(\.field.rawValue) == item.blocked, "\(item.body)")
            for issue in reading.dateIssues { #expect(issue.other?.line == item.line) }
        }
    }

    @Test func laterPageDoesNotBecomeAnAlternateSource() throws {
        let pages = [
            "Company: Sample\nPickup: 2028-02-29\nTotal: $800\nDelivery: 2028-03-07", "Check office hours.",
            "\nRecogida cancelada. Gate code 479055",
        ]
        let pdf = DocumentText(text: SpanNormalization.joinPages(pages), pageCount: pages.count)
        let reading = try OfferReading(pdf: pdf)
        #expect(reading.terms.pickup == nil && reading.terms.delivery?.earliestOn.description == "2028-03-07")
        #expect(reading.terms.total?.amountCents == 80000)
        #expect(reading.unresolved == [.pickup])
        let problem = try #require(reading.dateIssues.first)
        #expect(problem.other?.page == 3 && problem.other?.line == 2)
        #expect(problem.anchor.page == 1 && problem.anchor.line == 2)
        #expect(!problem.explanation.contains("479055"))
        let manual = try OfferReading(pasted: pages[0])
        #expect(!reading.anchors(for: manual.terms).contains { $0.field == .pickup })
        let unsupported = try OfferReading(pasted: "Pickup moved to March 2, 2028")
        #expect(unsupported.terms.pickup == nil && unsupported.dateIssues.isEmpty)
    }

    @Test func allReadersCountTheBlankLinesOfTheOriginalDocument() throws {
        let pages = ["\nPickup date: 2028-02-29\nTotal: $800", "\n\nReturn date: 2028-03-01"]
        let source = DocumentText(text: SpanNormalization.joinPages(pages), pageCount: 2)
        let scan = AgreementPriceScan(source: source, recognized: [1: pages[0], 2: pages[1]])
        let agreement = try OfferReading(pdf: source, rendered: scan)
        #expect(agreement.terms.total?.amountCents == 80000)
        #expect(agreement.anchors(for: agreement.terms).first { $0.field == .pickup }?.line == 2)
        #expect(agreement.anchors(for: agreement.terms).first { $0.field == .total }?.line == 3)
        let rental = try ReservationReading(pdf: source, rendered: scan)
        let original = try ReservationDocument(source)
        for (field, page, line) in [(ReservationField.startWindow, 1, 2), (.total, 1, 3), (.endWindow, 2, 3)] {
            let found = try #require(rental.anchors(for: rental.terms).first { $0.field == field })
            #expect(found.page == page && found.line == line)
            #expect(original.lines.contains { $0.id.line == line && $0.id.page == page })
        }
    }

    @Test func boundedAndFailClosed() throws {
        let source = [ScheduleSource(.pickup, line: 1)]
        func scan(_ text: String) -> ScheduleContext {
            .init([(nil, "Pickup: 2028-02-29\n" + text)], sources: source)
        }
        #expect(scan(String(repeating: "x", count: 4097)).issues.first?.limited == true)
        #expect(scan(String(repeating: "!\n", count: 16500)).issues.first?.limited == true)
        #expect(scan(String(repeating: "x", count: 4096)).issues.isEmpty)
        let late = scan(String(repeating: "Call before pickup\n", count: 6000) + "Pickup canceled")
        #expect(late.issues.first?.other?.line == 6002)
        let many = scan(String(repeating: "Pickup moved\n", count: 3000))
        #expect(many.issues.count == 1 && many.issues.first?.count == 3000)
    }
}
