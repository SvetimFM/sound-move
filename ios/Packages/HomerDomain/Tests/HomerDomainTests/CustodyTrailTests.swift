import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct CustodyTrailTests {
    private struct Example: Decodable {
        let rows: [EventEnvelope]
        let reference: String
        var scope: CustodyScope { .init(household: rows[0].householdId, move: rows[0].custodyLink!.moveId) }
        func review(_ selected: [EventEnvelope]? = nil) throws -> CustodyTrail {
            try CustodyTrail(selected ?? rows, in: scope)
        }
    }
    private func example() throws -> Example {
        try HomerJSON.decoder.decode(Example.self, from: VectorFixtures.load("schemas/vectors/custody.json"))
    }

    private func editing(_ original: EventEnvelope, _ change: (inout [String: Any]) -> Void) throws -> EventEnvelope {
        let bytes = try HomerJSON.encoder.encode(original)
        var obj = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        change(&obj)
        return try HomerJSON.decoder.decode(EventEnvelope.self, from: JSONSerialization.data(withJSONObject: obj))
    }
    private func changing(_ original: EventEnvelope, _ key: String, _ value: Any) throws -> EventEnvelope {
        try editing(original) { record in
            var link = record["custodyLink"] as? [String: Any] ?? [:]
            link[key] = value
            record["custodyLink"] = link
        }
    }
    private func unlinked(_ original: EventEnvelope) -> EventEnvelope {
        original.replacingTiming(nil, custodyLink: nil)
    }

    @Test func allFourLinksAndTheReferenceMatchIndependentBytes() throws {
        let e = try example()
        var parent: EventEnvelope?
        for sample in e.rows {
            try sample.validate()
            let linked = try CustodyEvidence.preparing(unlinked(sample), in: e.scope, after: parent)
            #expect(linked.custodyLink == sample.custodyLink)
            #expect(try CustodyEvidence.preparing(linked, in: e.scope, after: parent) == linked)
            parent = linked
        }
        let trail = try e.review()
        #expect(trail.writerCount == 1 && trail.matching == 4 && trail.unconfirmed == 4)
        #expect(trail.concerns.isEmpty && trail.unlinked == 0)
        #expect(trail.reference == e.reference)
        #expect(trail.files.count == 1 && trail.files.first?.kind == .document)
        #expect(trail.entries.first?.title == "Received damaged")
        #expect(trail.entries.last?.step == "Device 1 · step 1")
        #expect(try e.review(Array(e.rows.reversed())) == trail)
        for _ in 0..<12 { #expect(try e.review(e.rows.shuffled()) == trail) }
        #expect(!e.reference.contains("Café") && !e.reference.contains("240000"))
    }

    @Test func laterServerTimeChangesNeitherReceiptNorLink() throws {
        let e = try example()
        let clock = Date(timeIntervalSince1970: 1)
        let rows = e.rows.map { $0.withRecordedAt(clock) }
        let confirmed = try e.review(rows)
        #expect(confirmed.reference == e.reference)
        #expect(confirmed.unconfirmed == 0 && confirmed.matching == 4)
        #expect(confirmed.entries.allSatisfy { $0.recordedAt == clock && $0.occurredAt > clock })
        let legacy = unlinked(e.rows[1]).withRecordedAt(clock)
        #expect(try CustodyEvidence.preparing(legacy, in: e.scope, after: nil) == legacy)
        let old = try e.review([legacy])
        #expect(old.unlinked == 1 && old.matching == 0 && old.unconfirmed == 0)
        #expect(old.reference != nil)
    }

    @Test func aNewDeviceOrAnotherHouseholdNeverContinuesAnExistingSequence() throws {
        let e = try example()
        let writer = UUID()
        let fromOther = try editing(unlinked(e.rows[2])) {
            $0["deviceId"] = writer.uuidString
            $0["id"] = UUID().uuidString
            $0["occurredAt"] = "2026-09-20T10:00:00.123Z"
        }
        let mixed = try CustodyEvidence.preparing(fromOther, in: e.scope, after: e.rows[1])
        #expect(mixed.custodyLink == nil)
        let own = try CustodyEvidence.preparing(fromOther, in: e.scope, after: nil)
        #expect(own.custodyLink?.position == 1 && own.custodyLink?.previousSha256 == nil)
        let both = try e.review(e.rows + [own])
        #expect(both.writerCount == 2 && both.matching == 5 && both.reference != e.reference)
        let second = try editing(e.rows[0]) { $0["householdId"] = UUID().uuidString }
        let different = try editing(e.rows[0]) { dict in
            var body = dict["event"] as? [String: Any] ?? [:]
            body["moveId"] = UUID().uuidString
            dict["event"] = body
        }
        let wrongStream = try editing(e.rows[1]) { $0["streamType"] = "box" }
        let wrongOwner = try editing(e.rows[0]) { $0["streamId"] = UUID().uuidString }
        let excluded = try e.review([second, different, wrongStream, wrongOwner])
        #expect(excluded.entries.isEmpty && excluded.reference == nil)
        #expect(excluded.compare(e.reference) == .unavailable)
        #expect(try e.review(e.rows + [second, different, wrongStream, wrongOwner]) == e.review())
    }

    @Test func changedMoneyAndTimingAffectTheContentCheck() throws {
        let e = try example()
        let change = try editing(e.rows[1]) { dict in
            var body = dict["event"] as? [String: Any] ?? [:]
            body["amount"] = ["currency": "USD", "amountCents": 240001]
            dict["event"] = body
        }
        let dates = try editing(e.rows[1]) { $0["occurredAt"] = "2026-11-02T15:10:01.002Z" }
        let identity = try editing(e.rows[1]) { $0["deviceId"] = UUID().uuidString }
        for altered in [change, dates, identity] {
            let revision = try e.review([e.rows[0], altered, e.rows[2], e.rows[3]])
            let mark = revision.entries.first { $0.id == altered.id }
            #expect(mark?.status == .different)
            #expect(revision.compare(e.reference) == .different)
            #expect(!revision.concerns.isEmpty)
        }
    }

    @Test func missingDifferentAndCompetingParentsHaveSeparateLabels() throws {
        let e = try example()
        let a = e.rows[0]
        let b = e.rows[1]
        let c = e.rows[2]
        let missing = try e.review([b, c])
        #expect(missing.matching == 1 && missing.concerns.first?.status == .missing)
        let other = try editing(unlinked(a)) { $0["id"] = UUID().uuidString }
        let newRoot = try CustodyEvidence.preparing(other, in: e.scope, after: nil)
        let conflict = try e.review([a, newRoot, b, c])
        #expect(conflict.entries.filter { $0.status == .duplicate }.count == 3)
        let swapped = try e.review([newRoot, b, c])
        #expect(swapped.concerns.first?.status == .wrongPrevious)
        let reverse = try e.review([c, b, a])
        #expect(reverse.matching == 3 && reverse.concerns.isEmpty)
        #expect(reverse.compare(e.reference) == .different)
        let old = try e.review([unlinked(a), b, c])
        #expect(old.unlinked == 1 && old.concerns.first?.status == .missing)
        #expect(old.compare(e.reference) == .different)
    }

    @Test func invalidAndForwardLinksStayVisibleAndAreNeverRepaired() throws {
        let e = try example()
        let b = e.rows[1]
        let cases: [(String, Any, CustodyStatus)] = [
            ("version", 7, .unsupported), ("moveId", UUID().uuidString, .misplaced),
            ("position", 0, .malformed), ("position", Int.min, .malformed),
            ("position", Int.max, .malformed), ("sha256", "abc", .malformed),
            ("sha256", String(repeating: "A", count: 64), .malformed),
            ("previousSha256", NSNull(), .malformed), ("previousSha256", String(repeating: "a", count: 64), .different),
        ]
        for (key, value, expected) in cases {
            let altered = try changing(b, key, value)
            let report = try e.review([e.rows[0], altered])
            #expect(report.entries.first?.status == expected)
            #expect(try CustodyEvidence.preparing(altered, in: e.scope, after: e.rows[0]) == altered)
        }
        let newer = try editing(b) { $0["schemaVersion"] = 2 }
        #expect(try e.review([newer]).entries.first?.status == .unsupported)
        #expect(Set(CustodyStatus.allCases.map(\.title)).count == CustodyStatus.allCases.count)
    }

    @Test func referenceEntryNeverMatchesFromAPrefixOrNearlyCorrectText() throws {
        let e = try example()
        let trail = try e.review()
        #expect(trail.compare(e.reference) == .same)
        #expect(trail.compare("  " + e.reference.uppercased() + "\r\n") == .same)
        #expect(trail.compare("  ") == .empty)
        for invalid in [
            "H1-", String(e.reference.dropFirst(3)), String(e.reference.dropLast()), e.reference + "a",
            "H2-" + String(e.reference.dropFirst(3)), "H1-" + String(repeating: "g", count: 64),
            "H1-" + String(repeating: "Ａ", count: 64), "H1-55555555\u{200b}",
        ] {
            #expect(trail.compare(invalid) == .invalid)
        }
        #expect(trail.compare("H1-" + String(repeating: "0", count: 64)) == .different)
    }
}
