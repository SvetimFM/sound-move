import Foundation
import Testing
import HomerContracts

@testable import CodegenCoverage

/// Mirrors HomerContractsTests/FixtureRoundTripTests.swift, but over the codegen's own
/// test-only schema set (tools/codegen/test/fixtures/, generated here by `runCodegenCoverage`),
/// so every emitter feature it exercises - maps, nested nullable refs, unions and enums -
/// compiles and runs under `swift test`, not just Vitest snapshots.
enum CoverageFixtureRoundTrip {
    static func fixtureURLs(forType typeName: String) throws -> [URL] {
        guard let resourceURL = Bundle.module.resourceURL else {
            Issue.record("CodegenCoverageTests bundle has no resourceURL")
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

@Test func colorFixturesRoundTrip() throws { try CoverageFixtureRoundTrip.verify(Color.self, directory: "Color") }
@Test func labelFixturesRoundTrip() throws { try CoverageFixtureRoundTrip.verify(Label.self, directory: "Label") }
@Test func widgetFixturesRoundTrip() throws { try CoverageFixtureRoundTrip.verify(Widget.self, directory: "Widget") }
@Test func pingFixturesRoundTrip() throws { try CoverageFixtureRoundTrip.verify(Ping.self, directory: "Ping") }
@Test func pongFixturesRoundTrip() throws { try CoverageFixtureRoundTrip.verify(Pong.self, directory: "Pong") }
@Test func signalFixturesRoundTrip() throws { try CoverageFixtureRoundTrip.verify(Signal.self, directory: "Signal") }
@Test func circleFixturesRoundTrip() throws { try CoverageFixtureRoundTrip.verify(Circle.self, directory: "Circle") }
@Test func squareFixturesRoundTrip() throws { try CoverageFixtureRoundTrip.verify(Square.self, directory: "Square") }
@Test func shapeFixturesRoundTrip() throws { try CoverageFixtureRoundTrip.verify(Shape.self, directory: "Shape") }
@Test func constrainedFixturesRoundTrip() throws { try CoverageFixtureRoundTrip.verify(Constrained.self, directory: "Constrained") }
