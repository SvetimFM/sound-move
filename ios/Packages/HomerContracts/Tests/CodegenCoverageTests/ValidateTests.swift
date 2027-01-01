import Foundation
import Testing
import HomerContracts

@testable import CodegenCoverage

/// Exercises the generated `validate() throws` (tools/codegen/src/emit-swift.ts) against the
/// codegen's own test-only schema set, covering every validation keyword
/// schemas/README.md allows (`Constrained`), recursion with pointer-prefixing into a nested
/// struct, an array and a map (`Widget`/`Constrained`), and rejection of `.unrecognized` enum
/// and union values (`Color`, `Signal`).

private func validLabel() -> Label { Label(text: "hi") }

private func validConstrained() -> Constrained {
    Constrained(code: "AB", score: 50, ratio: 0.5, tags: ["a", "b"], primaryLabel: validLabel())
}

private func expectInvalid(_ body: () throws -> Void, pointer: String, keyword: String) {
    do {
        try body()
        Issue.record("expected validate() to throw")
    } catch let error as ValidationError {
        #expect(error.pointer == pointer)
        #expect(error.keyword == keyword)
    } catch {
        Issue.record("expected a ValidationError, got \(error)")
    }
}

// --- A valid instance passes every keyword's check at once ------------------------------

@Test func validConstrainedInstancePasses() throws {
    try validConstrained().validate()
}

@Test func validWidgetFixturePasses() throws {
    // Every Label nested inside (primaryLabel/secondaryLabel/labels/maybeLabels/labelsByKey/
    // labelsByKeyMaybe) has non-empty text in the committed fixture, satisfying Label's
    // minLength:1 added for this test suite.
    let urls = try CoverageFixtureRoundTrip.fixtureURLs(forType: "Widget")
    for url in urls {
        let widget = try HomerJSON.decoder.decode(Widget.self, from: Data(contentsOf: url))
        try widget.validate()
    }
}

// --- string: minLength, maxLength, pattern -----------------------------------------------

@Test func minLengthViolation() {
    let value = Constrained(code: "A", score: 50, ratio: 0.5, tags: ["a"], primaryLabel: validLabel())
    expectInvalid({ try value.validate() }, pointer: "/code", keyword: "minLength")
}

@Test func maxLengthViolation() {
    let value = Constrained(code: "ABCDEF", score: 50, ratio: 0.5, tags: ["a"], primaryLabel: validLabel())
    expectInvalid({ try value.validate() }, pointer: "/code", keyword: "maxLength")
}

@Test func patternViolation() {
    let value = Constrained(code: "ab", score: 50, ratio: 0.5, tags: ["a"], primaryLabel: validLabel())
    expectInvalid({ try value.validate() }, pointer: "/code", keyword: "pattern")
}

// --- integer: minimum, maximum -------------------------------------------------------------

@Test func minimumViolation() {
    let value = Constrained(code: "AB", score: -1, ratio: 0.5, tags: ["a"], primaryLabel: validLabel())
    expectInvalid({ try value.validate() }, pointer: "/score", keyword: "minimum")
}

@Test func maximumViolation() {
    let value = Constrained(code: "AB", score: 101, ratio: 0.5, tags: ["a"], primaryLabel: validLabel())
    expectInvalid({ try value.validate() }, pointer: "/score", keyword: "maximum")
}

// --- number: exclusiveMinimum, exclusiveMaximum --------------------------------------------

@Test func exclusiveMinimumViolation() {
    let value = Constrained(code: "AB", score: 50, ratio: 0, tags: ["a"], primaryLabel: validLabel())
    expectInvalid({ try value.validate() }, pointer: "/ratio", keyword: "exclusiveMinimum")
}

@Test func exclusiveMaximumViolation() {
    let value = Constrained(code: "AB", score: 50, ratio: 1, tags: ["a"], primaryLabel: validLabel())
    expectInvalid({ try value.validate() }, pointer: "/ratio", keyword: "exclusiveMaximum")
}

// --- array: minItems, maxItems, uniqueItems -------------------------------------------------

@Test func minItemsViolation() {
    let value = Constrained(code: "AB", score: 50, ratio: 0.5, tags: [], primaryLabel: validLabel())
    expectInvalid({ try value.validate() }, pointer: "/tags", keyword: "minItems")
}

@Test func maxItemsViolation() {
    let value = Constrained(code: "AB", score: 50, ratio: 0.5, tags: ["a", "b", "c", "d"], primaryLabel: validLabel())
    expectInvalid({ try value.validate() }, pointer: "/tags", keyword: "maxItems")
}

@Test func uniqueItemsViolation() {
    let value = Constrained(code: "AB", score: 50, ratio: 0.5, tags: ["a", "a"], primaryLabel: validLabel())
    expectInvalid({ try value.validate() }, pointer: "/tags", keyword: "uniqueItems")
}

// --- recursion: a nested ref's own violation is rethrown with the field prefixed -----------

@Test func nestedStructViolationIsPrefixedWithTheFieldPointer() {
    let value = Constrained(code: "AB", score: 50, ratio: 0.5, tags: ["a"], primaryLabel: Label(text: ""))
    expectInvalid({ try value.validate() }, pointer: "/primaryLabel/text", keyword: "minLength")
}

@Test func arrayItemViolationIsPrefixedWithTheIndex() {
    let widget = Widget(
        id: UUID(), nickname: nil, count: 1, weight: nil, isActive: true,
        createdAt: Date(), bornOn: nil, homepage: "https://example.com",
        contactEmail: nil, color: .red, mood: nil,
        primaryLabel: validLabel(), secondaryLabel: nil,
        labels: [Label(text: "ok"), Label(text: "")],
        maybeLabels: [], labelsByKey: [:], labelsByKeyMaybe: [:]
    )
    expectInvalid({ try widget.validate() }, pointer: "/labels/1/text", keyword: "minLength")
}

@Test func mapValueViolationIsPrefixedWithTheKey() {
    let widget = Widget(
        id: UUID(), nickname: nil, count: 1, weight: nil, isActive: true,
        createdAt: Date(), bornOn: nil, homepage: "https://example.com",
        contactEmail: nil, color: .red, mood: nil,
        primaryLabel: validLabel(), secondaryLabel: nil,
        labels: [], maybeLabels: [],
        labelsByKey: ["k": Label(text: "")], labelsByKeyMaybe: [:]
    )
    expectInvalid({ try widget.validate() }, pointer: "/labelsByKey/k/text", keyword: "minLength")
}

// --- enum: an unrecognized value is always invalid to write --------------------------------

@Test func unrecognizedEnumIsInvalid() {
    let color = Color(rawValue: "purple")
    expectInvalid({ try color.validate() }, pointer: "", keyword: "enum")
}

@Test func recognizedEnumIsValid() throws {
    try Color.red.validate()
}

// --- union: an unrecognized member is always invalid; a recognized one recurses unprefixed --

@Test func unrecognizedUnionMemberIsInvalid() {
    let signal = Signal.unrecognized(type: "signal.unknown", raw: .object([:]))
    expectInvalid({ try signal.validate() }, pointer: "", keyword: "discriminator")
}

@Test func unionMemberViolationIsNotPrefixedByTheCaseName() {
    // Ping.sequence has minimum: 0 (added for this test). A violation inside the active member
    // surfaces at the member's own pointer ("/sequence"), not "/ping/sequence": the member's
    // fields sit at the same JSON level as the union itself.
    let signal = Signal.ping(Ping(type: "signal.ping", sequence: -1))
    expectInvalid({ try signal.validate() }, pointer: "/sequence", keyword: "minimum")
}

@Test func validUnionMemberRecursesWithoutThrowing() throws {
    try Signal.pong(Pong(type: "signal.pong", sequence: 5)).validate()
}
