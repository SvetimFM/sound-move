import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private struct RedactionCase: Decodable {
    let name: String
    let input: String
    let expected: String
}

private struct RedactionVectors: Decodable {
    let description: String
    let cases: [RedactionCase]
}

/// Parity with `packages/ai/src/redact-class-e.ts`'s `redactClassE`, driven entirely from
/// `schemas/vectors/class-e-redaction.json` - the shared contract
/// (docs/briefs/phase-1b-ios-quote-flow.md: "Redact class E on device before anything leaves the
/// device").
@Test func classERedactionVectors() throws {
    let vectors = try VectorFixtures.decode(RedactionVectors.self, fromVector: "class-e-redaction.json")
    #expect(vectors.cases.count >= 20, "expected at least one vector per redaction rule")

    for testCase in vectors.cases {
        let actual = ClassERedaction.redactClassE(testCase.input)
        #expect(actual == testCase.expected, "case \"\(testCase.name)\": \(String(reflecting: testCase.input)) -> \(String(reflecting: actual)), expected \(String(reflecting: testCase.expected))")
    }
}

@Test func draftReviewAllowsOrdinaryAmountsAndRechecksEveryEdit() throws {
    let cases = try VectorFixtures.decode(RedactionVectors.self, fromVector: "class-e-redaction.json").cases
    for entry in cases {
        #expect(ClassERedaction.canShareDraft(entry.input) == (entry.input == entry.expected))
        #expect(ClassERedaction.redactClassE(entry.expected) == entry.expected)
    }
    for unsafe in ["", " \n", "Check\u{202e} here", "Name:\u{0}123", String(repeating: "x", count: 800_001)] {
        #expect(!ClassERedaction.canShareDraft(unsafe))
    }
    let normal = "Please confirm in writing.\r\nTotal $1,240.45."
    #expect(ClassERedaction.canShareDraft(normal))
    let changed = normal + "\nIntercom: 1 9 9 1."
    #expect(!ClassERedaction.canShareDraft(changed))
    #expect(FinalizedMessageBody.finalize(changed).text == normal + "\nIntercom: [REDACTED].")
}

@Test func longDocumentRemovesEveryRecognizedValueBeforeGatewayUse() throws {
    let text = String(repeating: "Gate code gate code gate code.\nBuzzer: 211633 or 829103. Deposit $300.\n", count: 2700)
    let cleaned = ClassERedaction.redact(DocumentText(text: text, pageCount: 1)).text
    #expect(cleaned.components(separatedBy: "[REDACTED]").count == 5401)
    #expect(cleaned.components(separatedBy: "$300").count == 2701)
    #expect(!cleaned.contains("211633") && !cleaned.contains("829103"))
}
