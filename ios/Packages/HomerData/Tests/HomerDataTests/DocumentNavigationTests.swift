import Foundation
import PDFKit
import Testing

@testable import HomerData

@Suite struct DocumentNavigationTests {
    @Test func onlyAPageInTheDisplayedDocumentIsEligible() throws {
        let local = PDFDocument()
        let other = PDFDocument()
        let one = PDFPage()
        let two = PDFPage()
        let foreign = PDFPage()
        local.insert(one, at: 0)
        local.insert(two, at: 1)
        other.insert(foreign, at: 0)
        let go = PDFActionGoTo(destination: .init(page: two, at: .zero))
        #expect(DocumentNavigation.destination(for: go, in: local)?.page === two)
        #expect(DocumentNavigation.destination(for: go, in: nil) == nil)
        #expect(DocumentNavigation.destination(for: go, in: other) == nil)
        let wrong = PDFActionGoTo(destination: .init(page: foreign, at: .zero))
        #expect(DocumentNavigation.destination(for: wrong, in: local) == nil)
        local.removePage(at: 1)
        #expect(DocumentNavigation.destination(for: go, in: local) == nil)
    }
    @Test func openingPaymentOrOtherResourcesIsNeverImplicit() throws {
        let document = PDFDocument()
        document.insert(PDFPage(), at: 0)
        for raw in [
            "https://example.invalid/pay", "tel:+12065550123", "mailto:example@example.invalid",
            "file:///tmp/example.pdf", "sms:2065550123", "https://www.utc.wa.gov/hiring-mover",
        ] {
            let url = try #require(URL(string: raw))
            #expect(DocumentNavigation.destination(for: PDFActionURL(url: url), in: document) == nil)
        }
    }
}
