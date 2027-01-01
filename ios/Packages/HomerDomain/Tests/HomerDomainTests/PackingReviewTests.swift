import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct PackingReviewTests {
    struct Examples: Decodable {
        let valid, invalid, adviceFields, planFields: [String]
        let adviceInput: PackingGuidanceInput
        let guidance: PackingGuidanceResponse
        let planInput: PlanPackingInput
        let plan: PlanPackingResponse
    }
    private func fixtures() throws -> Examples {
        try VectorFixtures.decode(Examples.self, fromVector: "packing-replies.json")
    }
    @Test func readTheSameTextsAsTheService() throws {
        let data = try fixtures()
        #expect(data.valid.count >= 20 && data.invalid.count >= 60)
        for phrase in data.valid { #expect(PackingText.permitted(phrase), "Ordinary packing text \(phrase)") }
        for phrase in data.invalid { #expect(!PackingText.permitted(phrase), "Withhold \(phrase)") }
    }
    @Test func acceptedAfterEscalationAndReview() throws {
        let data = try fixtures()
        try data.adviceInput.validate()
        try data.planInput.validate()
        #expect(data.guidance.output.actions.count == 6)
        #expect(PackingReview.valid(data.guidance))
        #expect(data.plan.output.boxes[0].estimatedWeight.highLb > 80)
        #expect(PackingReview.valid(data.plan, input: data.planInput))
    }

    private enum BadFixture: Error { case path }
    private func replace<T: Codable>(_ value: T, _ field: String, _ replacement: Any) throws -> T {
        func change(_ input: Any, _ components: ArraySlice<Substring>) throws -> Any {
            guard let key = components.first else { return replacement }
            if var dictionary = input as? [String: Any], let next = dictionary[String(key)] {
                dictionary[String(key)] = try change(next, components.dropFirst())
                return dictionary
            }
            if var array = input as? [Any], let index = Int(key), array.indices.contains(index) {
                array[index] = try change(array[index], components.dropFirst())
                return array
            }
            throw BadFixture.path
        }
        let original = try JSONSerialization.jsonObject(with: HomerJSON.encoder.encode(value))
        let updated = try change(original, field.split(separator: ".")[...])
        return try HomerJSON.decoder.decode(T.self, from: JSONSerialization.data(withJSONObject: updated))
    }

    @Test func everyDisplayAndReferenceFieldIsChecked() throws {
        let data = try fixtures()
        let risks = [
            "  ", "Write the gate_code here", "call.me.invalid", "Pay the mover", "Wash\nthen seal", "Enter the P.I.N.",
        ]
        for field in data.adviceFields {
            for risk in risks {
                let bad = try replace(data.guidance, "output." + field, risk)
                #expect(!PackingReview.valid(bad), "Item \(field) contained \(risk)")
            }
        }
        for field in data.planFields {
            for risk in risks {
                let bad = try replace(data.plan, "output." + field, risk)
                #expect(!PackingReview.valid(bad, input: data.planInput), "Plan \(field) contained \(risk)")
            }
        }
    }

    @Test func refuseCorruptReceiptsAndReversedRanges() throws {
        let data = try fixtures()
        let common: [(String, Any)] = [
            ("attempts", []), ("attempts.0.task", "extract_quote"), ("attempts.1.task", "walkthrough_step"),
            ("attempts.0.taskVersion", "1"), ("attempts.1.taskVersion", "3"),
            ("attempts.0.outcome", "valid"), ("attempts.1.outcome", "inconsistent"),
            ("attempts.1.model", "test.example"), ("attempts.0.model", "pay_now"),
            ("attempts.1.adapter", "bad adapter"), ("attempts.0.costMicroUsd", -1),
            ("attempts.1.inputTokens", -1), ("attempts.0.outputTokens", 10_000_001),
            ("attempts.0.latencyMs", 86_400_001),
        ]
        let advice: [(String, Any)] = [
            ("output.actions", []), ("output.actions.0.type", "custom"),
            ("output.actions.1.quantity.lowCount", 13), ("output.actions.1.quantity.highCount", 501),
            ("output.actions.2.minutes.lowMin", 73), ("output.actions.2.minutes.highMin", 1441),
            ("output.actions.4.options", ["Yes", " YES "]), ("output.actions.4.id", "disclose.me"),
        ]
        for (path, value) in common + advice {
            let invalid = try replace(data.guidance, path, value)
            #expect(!PackingReview.valid(invalid), "Item \(path)")
        }
        let plan: [(String, Any)] = [
            ("output.boxes.0.estimatedWeight.lowLb", 99), ("output.materials.0.quantity.low", 30),
            ("output.boxes.0.roomIndex", 1), ("output.boxes.0.itemRefs", [UUID().uuidString]),
            ("output.questions.0.options", ["Same", "same"]), ("output.questions.0.relatedBoxRef", "box-2"),
            ("verification.structuralChecks.0.passed", false),
            ("verification.structuralChecks.0.description", "Sign the agreement"),
            ("verification.softFlags.0.reason", "Choose a deposit"), ("verification.softFlags.0.boxRefs", ["box-99"]),
        ]
        for (path, value) in common + plan {
            let invalid = try replace(data.plan, path, value)
            #expect(!PackingReview.valid(invalid, input: data.planInput), "Plan \(path)")
        }
    }
}
