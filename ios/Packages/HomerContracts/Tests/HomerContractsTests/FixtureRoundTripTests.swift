import Foundation
import Testing

@testable import HomerContracts

/// For every type generated from schemas/, the committed fixtures (copied from
/// schemas/fixtures/ by `pnpm codegen`) must: decode; survive decode -> encode -> decode with
/// an equal value; and re-encode with exactly the same JSON keys at every level as the fixture.
enum FixtureRoundTrip {
    static func fixtureURLs(forType typeName: String) throws -> [URL] {
        guard let resourceURL = Bundle.module.resourceURL else {
            Issue.record("HomerContractsTests bundle has no resourceURL")
            return []
        }
        let directory = resourceURL.appendingPathComponent("Fixtures").appendingPathComponent(typeName)
        guard FileManager.default.fileExists(atPath: directory.path) else {
            Issue.record("No fixtures directory for \(typeName) at \(directory.path)")
            return []
        }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Whether every object in `a` has the same set of keys as the corresponding object in `b`,
    /// at every level. Scalars and array lengths are not compared here: value equality is
    /// checked separately via the concrete type's `Equatable` conformance.
    static func sameKeysAtEveryLevel(_ a: JSONValue, _ b: JSONValue) -> Bool {
        switch (a, b) {
        case (.object(let objA), .object(let objB)):
            guard Set(objA.keys) == Set(objB.keys) else { return false }
            return objA.keys.allSatisfy { key in
                guard let valueA = objA[key], let valueB = objB[key] else { return false }
                return sameKeysAtEveryLevel(valueA, valueB)
            }
        case (.array(let arrA), .array(let arrB)):
            guard arrA.count == arrB.count else { return false }
            return zip(arrA, arrB).allSatisfy { sameKeysAtEveryLevel($0, $1) }
        default:
            return true
        }
    }

    static func verify<T: Codable & Hashable>(_ type: T.Type, directory: String) throws {
        let urls = try fixtureURLs(forType: directory)
        #expect(!urls.isEmpty, "no fixtures found for \(directory)")

        for url in urls {
            let data = try Data(contentsOf: url)

            let decoded = try HomerJSON.decoder.decode(T.self, from: data)
            let encoded = try HomerJSON.encoder.encode(decoded)
            let redecoded = try HomerJSON.decoder.decode(T.self, from: encoded)
            #expect(decoded == redecoded, "decode -> encode -> decode changed the value for \(url.lastPathComponent)")

            let originalJSON = try HomerJSON.decoder.decode(JSONValue.self, from: data)
            let encodedJSON = try HomerJSON.decoder.decode(JSONValue.self, from: encoded)
            #expect(
                sameKeysAtEveryLevel(originalJSON, encodedJSON),
                "encoded JSON keys differ from the fixture for \(url.lastPathComponent)"
            )
        }
    }
}

@Test func actorFixturesRoundTrip() throws { try FixtureRoundTrip.verify(Actor.self, directory: "Actor") }
@Test func sourceLocatorFixturesRoundTrip() throws { try FixtureRoundTrip.verify(SourceLocator.self, directory: "SourceLocator") }
@Test func sourceRefFixturesRoundTrip() throws { try FixtureRoundTrip.verify(SourceRef.self, directory: "SourceRef") }
@Test func extractorFixturesRoundTrip() throws { try FixtureRoundTrip.verify(Extractor.self, directory: "Extractor") }
@Test func provenanceFixturesRoundTrip() throws { try FixtureRoundTrip.verify(Provenance.self, directory: "Provenance") }
@Test func moneyFixturesRoundTrip() throws { try FixtureRoundTrip.verify(Money.self, directory: "Money") }
@Test func volumeRangeFixturesRoundTrip() throws { try FixtureRoundTrip.verify(VolumeRange.self, directory: "VolumeRange") }
@Test func addressFixturesRoundTrip() throws { try FixtureRoundTrip.verify(Address.self, directory: "Address") }
@Test func dateWindowFixturesRoundTrip() throws { try FixtureRoundTrip.verify(DateWindow.self, directory: "DateWindow") }
@Test func homeKindFixturesRoundTrip() throws { try FixtureRoundTrip.verify(HomeKind.self, directory: "HomeKind") }
@Test func streamTypeFixturesRoundTrip() throws { try FixtureRoundTrip.verify(StreamType.self, directory: "StreamType") }
@Test func captureIntentFixturesRoundTrip() throws { try FixtureRoundTrip.verify(CaptureIntent.self, directory: "CaptureIntent") }
@Test func homeAddedFixturesRoundTrip() throws { try FixtureRoundTrip.verify(HomeAdded.self, directory: "HomeAdded") }
@Test func householdCreatedFixturesRoundTrip() throws { try FixtureRoundTrip.verify(HouseholdCreated.self, directory: "HouseholdCreated") }
@Test func moveCreatedFixturesRoundTrip() throws { try FixtureRoundTrip.verify(MoveCreated.self, directory: "MoveCreated") }
@Test func moveDateWindowChangedFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(MoveDateWindowChanged.self, directory: "MoveDateWindowChanged")
}
@Test func homerEventFixturesRoundTrip() throws { try FixtureRoundTrip.verify(HomerEvent.self, directory: "HomerEvent") }
@Test func eventEnvelopeFixturesRoundTrip() throws { try FixtureRoundTrip.verify(EventEnvelope.self, directory: "EventEnvelope") }

// Phase 1c-review: inventory review events.
@Test func itemAddedFixturesRoundTrip() throws { try FixtureRoundTrip.verify(ItemAdded.self, directory: "ItemAdded") }
@Test func itemCorrectedFixturesRoundTrip() throws { try FixtureRoundTrip.verify(ItemCorrected.self, directory: "ItemCorrected") }
@Test func observationRecordedFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(ObservationRecorded.self, directory: "ObservationRecorded")
}

// Phase 2b: home size and item disposition ("Make everything fit").
@Test func areaRangeFixturesRoundTrip() throws { try FixtureRoundTrip.verify(AreaRange.self, directory: "AreaRange") }
@Test func itemDispositionFixturesRoundTrip() throws { try FixtureRoundTrip.verify(ItemDisposition.self, directory: "ItemDisposition") }
@Test func homeSizeSetFixturesRoundTrip() throws { try FixtureRoundTrip.verify(HomeSizeSet.self, directory: "HomeSizeSet") }
@Test func itemDispositionSetFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(ItemDispositionSet.self, directory: "ItemDispositionSet")
}

// Core 3: packing_guidance (self-packing guidance).
@Test func quantityRangeFixturesRoundTrip() throws { try FixtureRoundTrip.verify(QuantityRange.self, directory: "QuantityRange") }
@Test func durationRangeFixturesRoundTrip() throws { try FixtureRoundTrip.verify(DurationRange.self, directory: "DurationRange") }
@Test func packingGuidanceImageFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(PackingGuidanceImage.self, directory: "PackingGuidanceImage")
}
@Test func packingGuidanceItemFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(PackingGuidanceItem.self, directory: "PackingGuidanceItem")
}
@Test func packingGuidanceInputFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(PackingGuidanceInput.self, directory: "PackingGuidanceInput")
}
@Test func guidanceTechniqueActionFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(GuidanceTechniqueAction.self, directory: "GuidanceTechniqueAction")
}
@Test func guidanceMaterialsActionFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(GuidanceMaterialsAction.self, directory: "GuidanceMaterialsAction")
}
@Test func guidanceTimeEstimateActionFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(GuidanceTimeEstimateAction.self, directory: "GuidanceTimeEstimateAction")
}
@Test func guidanceWarningActionFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(GuidanceWarningAction.self, directory: "GuidanceWarningAction")
}
@Test func guidanceAskUserActionFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(GuidanceAskUserAction.self, directory: "GuidanceAskUserAction")
}
@Test func guidanceNoteActionFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(GuidanceNoteAction.self, directory: "GuidanceNoteAction")
}
@Test func guidanceCardFixturesRoundTrip() throws { try FixtureRoundTrip.verify(GuidanceCard.self, directory: "GuidanceCard") }
@Test func packingGuidanceOutputFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(PackingGuidanceOutput.self, directory: "PackingGuidanceOutput")
}
@Test func packingGuidanceResponseFixturesRoundTrip() throws {
    try FixtureRoundTrip.verify(PackingGuidanceResponse.self, directory: "PackingGuidanceResponse")
}
