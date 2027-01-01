import Foundation
import Testing

@testable import HomerDomain

@Suite struct WeightComparisonTests {
    private struct Cases: Decodable {
        struct Pasted: Decodable {
            let input: String
            let values: [String: Int]
        }
        struct Example: Decodable {
            let data: [String: String]
            let second: Bool?
            let first: Int
            let next, printedGap, secondPrintedGap: Int?
            let gaps: [String: Int]
            let outcome: String
        }
        struct Failure: Decodable {
            let data: [String: String]
            let second: Bool?
            let reason, field: String
        }
        let valid: [String: Int]
        let invalid, refuse: [String]
        let reads: [Pasted]
        let tests: [Example]
        let errors: [Failure]
        let en, es, askEn, askEs: String
    }
    private func sample() throws -> Cases { try VectorFixtures.decode(Cases.self, fromVector: "weight-check.json") }
    private func fields<T>(_ d: [String: T]) -> [WeightField: T] {
        Dictionary(uniqueKeysWithValues: d.map { (WeightField(rawValue: $0.key)!, $0.value) })
    }
    @Test func requiresTermsTimingAndMethod() {
        var cues = WeightGuidance()
        var demands = 0
        for trip in WeightTrip.allCases {
            cues.choose(trip)
            for method in WeightMethod.allCases {
                cues.choose(method)
                for moment in WeightMoment.allCases {
                    cues.choose(moment)
                    if cues.prompt() == .demand {
                        demands += 1
                        #expect(trip == .us && method == .origin && moment == .disclosed)
                    }
                    if trip == .unsure { #expect(cues.prompt() == .ask) }
                    if moment == .started && trip != .unsure { #expect(cues.prompt() == .papers) }
                    if trip == .us && moment == .pending { #expect(cues.prompt() == .waiting) }
                    if trip == .wa && moment == .before { #expect(cues.prompt() == .prices) }
                    #expect(cues.prompt(reweighed: true) == .papers)
                }
            }
        }
        #expect(demands == 1)
        cues.choose(.us)
        cues.choose(.destination)
        cues.choose(.pending)
        #expect(cues.procedure() == .backWeigh)
        cues.choose(.alternative)
        #expect(cues.procedure() == .platform)
        cues.choose(.wa)
        #expect(cues.moment == .unknown && cues.method == .unknown)
        cues.choose(.started)
        #expect(cues.procedure() == .after)
        #expect(cues.procedure(reweighed: true) == .savedReweigh)
        cues.choose(.us)
        #expect(cues.prompt() == .ask)
    }
    @Test func exactQuantitiesAndOriginalLabels() throws {
        let cases = try sample()
        for (raw, n) in cases.valid {
            #expect(WeightNumber.pounds(raw) == n)
            #expect(WeightNumber.pounds(WeightNumber.digits(n)) == n)
        }
        for raw in cases.invalid { #expect(WeightNumber.pounds(raw) == nil, "\(raw.debugDescription)") }
        #expect(WeightNumber.pounds(String(repeating: "1", count: 500000)) == nil)
        #expect(WeightNumber.fromRecord(0.29) == 29)
        #expect(WeightNumber.fromRecord(2_000_000) == 200_000_000)
        for n in [0, -1, 0.001, 0.2901, Double.nan, Double.infinity, 2_000_000.01] {
            #expect(WeightNumber.fromRecord(n) == nil)
        }
        for r in cases.reads { #expect(WeightNumber.readLines(r.input) == fields(r.values), "\(r.input)") }
        for bad in cases.refuse + [
            "Net 12 lb\n" + String(repeating: "X", count: 4100), "Net 12 lb" + String(repeating: "\n", count: 60),
        ] {
            #expect(WeightNumber.readLines(bad) == nil, "\(bad.prefix(150))")
        }
    }
    @Test func errorsNeverPairTwoTickets() throws {
        let cases = try sample()
        for f in cases.errors {
            let expected = WeightProblem(WeightWords.Key(rawValue: f.reason)!, WeightField(rawValue: f.field))
            #expect(throws: expected) {
                try WeightComparison(fields(f.data), second: f.second == true, confirmed: true)
            }
        }
        var data = fields(try #require(cases.tests.first).data)
        for f in WeightField.allCases {
            let before = data[f]
            for bad in cases.invalid where !bad.isEmpty {
                data[f] = bad
                #expect(throws: WeightProblem(.invalid, f)) {
                    try WeightComparison(data, second: true, confirmed: true)
                }
            }
            data[f] = before
        }
    }
    @Test func checkNetsAndIndependentDifferences() throws {
        let cases = try sample()
        for t in cases.tests {
            let raw = fields(t.data)
            let second = t.second == true
            #expect(throws: WeightProblem(.confirmPairs)) {
                try WeightComparison(raw, second: second, confirmed: false)
            }
            let r = try WeightComparison(raw, second: second, confirmed: true)
            #expect(r.first.net == t.first)
            #expect(r.first.netGap == t.printedGap)
            #expect(r.next?.net == t.next)
            #expect(r.next?.netGap == t.secondPrintedGap)
            #expect(r.outcome.rawValue == t.outcome)
            let diffs = Dictionary(uniqueKeysWithValues: r.gaps.map { ($0.label.rawValue, $0.difference) })
            #expect(diffs == t.gaps)
        }
    }
    @Test(arguments: [false, true]) func sameQuestionAndNoteAsGuide(spanish: Bool) throws {
        let cases = try sample()
        let w = WeightWords(spanish: spanish)
        let data = fields(try #require(cases.tests.first).data)
        let pair = try WeightComparison(data, second: true, confirmed: true)
        let one = try WeightComparison(data, second: false, confirmed: true)
        var cues = WeightGuidance()
        cues.choose(.us)
        cues.choose(.origin)
        cues.choose(.disclosed)
        #expect(cues.question(w, result: one) == (spanish ? cases.askEs : cases.askEn))
        #expect(pair.note(w) == (spanish ? cases.es : cases.en))
        let plain = cues.question(w, result: pair)
        #expect(plain == w[.papers] + "\n\n" + w[.netQuestion])
        #expect(
            cues.question(w, result: pair, include: true)
                == [plain, w[.header], pair.note(w)].joined(separator: "\n\n"))
        #expect(cues.question(w, noPounds: true) == w[.demand] + "\n\n" + w[.conversions])
    }
    @Test func canReconcileLongListsOfReadings() throws {
        // Use independent integer quantities, including a negative difference.
        var seed = 837
        func pick() -> Int {
            seed = (seed * 48271) % 2_147_483_647
            return seed % 199_999_999 + 1
        }
        func input(_ n: Int) -> String { "\(n/100)." + String(format: "%02d", n % 100) }
        for _ in 0..<2500 {
            let a = pick()
            let b = pick()
            let c = pick()
            let d = pick()
            let x = pick()
            let y = pick()
            if a == b || c == d { continue }
            let first = abs(a - b)
            let next = abs(c - d)
            let data: [WeightField: String] = [
                .gross: input(max(a, b)), .tare: input(min(a, b)), .againGross: input(max(c, d)),
                .againTare: input(min(c, d)), .offer: input(x), .bill: input(y),
            ]
            let result = try WeightComparison(data, second: true, confirmed: true)
            let expected = [first - x, y - first, next - first, y - next]
            #expect(result.gaps.map(\.difference) == expected)
        }
    }
}
