import Foundation
import Testing

@testable import HomerData

@Test func renderProducesWellFormedPDFBytes() {
    let data = TextPDFRenderer.render(title: "Crew briefing", bodyText: "Heavy and fragile items:\n- Dresser")
    #expect(data.count > 0)
    #expect(data.starts(with: Array("%PDF-".utf8)))
}

@Test func renderHandlesEmptyBodyTextWithoutCrashing() {
    let data = TextPDFRenderer.render(title: "Crew briefing", bodyText: "")
    #expect(data.count > 0)
    #expect(data.starts(with: Array("%PDF-".utf8)))
}

/// Long text must still produce a single well-formed document (not crash or loop forever) -
/// `render`'s own pagination loop is the thing under test here.
@Test func renderPaginatesLongTextWithoutHanging() {
    let longBody = Array(repeating: "A long line of crew briefing text that wraps across several lines of the page.", count: 200).joined(separator: "\n")
    let data = TextPDFRenderer.render(title: "Crew briefing", bodyText: longBody)
    #expect(data.count > 0)
    #expect(data.starts(with: Array("%PDF-".utf8)))
}
