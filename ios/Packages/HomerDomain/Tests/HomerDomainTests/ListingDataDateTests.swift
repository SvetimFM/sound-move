import Foundation
import Testing

@testable import HomerDomain

@Suite struct ListingDataDateTests {
    typealias Check = QuickMoverCheck
    struct Examples: Decodable {
        struct Case: Decodable {
            let source, kind: String
            let en, es, note: String?
        }
        let examples: [Case]
    }
    struct Singles: Decodable { let raw: [String: String] }
    static func record(_ key: String = "us") throws -> String {
        let fixture = try VectorFixtures.decode(Singles.self, fromVector: "mover-listing.json")
        return try #require(fixture.raw[key])
    }
    private func start() -> Check {
        var d = Check()
        d.answer(.route, .us)
        d.answer(.role, .carrier)
        return d
    }
    private let noon = Date(timeIntervalSince1970: 1_798_545_600)  // December 29, 2026 UTC
    @Test func readBilingualCalendarDaysWithoutGuessingOrRepairing() throws {
        let utc = try #require(TimeZone(secondsFromGMT: 0))
        let base = try Self.record()
        let rows = try VectorFixtures.decode(Examples.self, fromVector: "federal-data-date.json")
        #expect(rows.examples.count >= 52)
        for c in rows.examples {
            let raw = base.replacingOccurrences(of: "The data is from 12/12/2026", with: c.source)
            var d = start()
            d.pasteListing(raw)
            d.useListing(true)
            if c.kind == "unreadable" {
                #expect(d.listing == nil && !d.usingListing && d.report.alerts.contains(.noListing), "\(c.source)")
                continue
            }
            let stamp = try #require(d.listing?.stamp, "\(c.source)")
            #expect(stamp.kind.rawValue == c.kind, "\(c.source)")
            #expect(stamp.label(spanish: false) == c.en, "\(c.source)")
            #expect(stamp.label(spanish: true) == c.es, "\(c.source)")
            #expect(stamp.reminder(on: noon, timeZone: utc).rawValue == c.note, "\(c.source)")
            let impossible = c.kind == "impossible"
            #expect(d.previewIssues.contains(.dataInvalid) == impossible)
            #expect(d.report.alerts.contains(.dataInvalid) == impossible)
            #expect(d.usingListing != impossible)
            #expect((d.fromListing(.registryNumber) == nil) == impossible)
            #expect(d[.authority] == .unknown && !d.source && d[.response] == .waiting)
        }
    }
    @Test func sameDateButDifferentLocalToday() throws {
        let text = try Self.record().replacingOccurrences(of: "12/12/2026", with: "12/29/2026")
        let stamp = try #require(Check.readListing(route: .us, text: text)?.stamp)
        let before = noon.addingTimeInterval(-36000)
        let west = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let east = try #require(TimeZone(identifier: "Asia/Tokyo"))
        #expect(stamp.reminder(on: before, timeZone: west) == .dataFuture)
        #expect(stamp.reminder(on: before, timeZone: east) == .dataCurrent)
        #expect(stamp.reminder(on: noon, timeZone: west) == .dataCurrent)
        #expect(stamp.label(spanish: false) == "December 29, 2026")
        #expect(stamp.label(spanish: true) == "29 de diciembre de 2026")
    }
    @Test func keepRestrictionsEvenWhenTheDateIsImpossible() throws {
        let base = try Self.record()
        let phrases = MoverWords.Layout.statements
        let current = try #require(phrases.first { $0.value == .carrierText }?.key)
        for (kind, alert) in [(Check.Phrase.negativeText, Check.Phrase.listingBlock), (.brokerText, .listingRole)] {
            let statement = try #require(phrases.first { $0.value == kind }?.key)
            let wrong = base.replacingOccurrences(of: current, with: statement)
            var d = start()
            d.pasteListing(wrong)
            #expect(d.report.alerts.contains(alert))
            d.pasteListing(wrong.replacingOccurrences(of: "12/12/2026", with: "2/31/2025"))
            d.useListing(true)
            #expect(d.previewIssues.contains(alert) && d.previewIssues.contains(.dataInvalid))
            #expect(d.report.alerts.contains(alert) && d.report.alerts.contains(.dataInvalid))
            #expect(!d.usingListing && d.fromListing(.registryPhone) == nil)
            d.pasteListing(base)
            #expect(d.report.alerts.contains(.prior) && !d.usingListing)
            #expect(d.listing?.stamp?.kind == .dated)
        }
    }
    @Test func noInferencesFromAddressesOrEarlierPastes() throws {
        let base = try Self.record()
        var d = start()
        d.pasteListing(base)
        d.useListing(true)
        d.pasteListing(
            base.replacingOccurrences(of: "The data is from 12/12/2026\n", with: "")
                .replacingOccurrences(of: "SAMPLE WA", with: "SAMPLE WA 3/4/2026"))
        #expect(!d.usingListing && d.listing?.stamp?.kind == .missing)
        d.removeListing()
        #expect(d.listing == nil && !d.pasted)
        d.pasteListing(base)
        d.answer(.route, .wa)
        #expect(d.listing == nil && !d.pasted)
        d.pasteListing(try Self.record("wa"))
        #expect(d.listing != nil && d.listing?.stamp == nil)
        d.answer(.route, .us)
        for raw in [
            base + "\n" + base, base + String(repeating: " ", count: 16385),
            base.replacingOccurrences(of: "SAMPLE WA", with: "The data is from 12/12/2027"),
        ] {
            d.pasteListing(raw)
            #expect(d.listing == nil && d.report.alerts.contains(.noListing))
        }
    }
}
