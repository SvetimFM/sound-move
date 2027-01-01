import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct WorksheetPriceTests {
    private let es = RateWords(spanish: true)
    private let en = RateWords()
    private struct File: Decodable {
        struct Example: Decodable {
            let name: String
            let input: [String: String]
            let cents: [Int]
            let english, spanish: [String]
        }
        struct Failure: Decodable {
            let input: [String: String]
            let warning: String
        }
        let examples: [Example]
        let rejects: [Failure]
    }
    private func entry(_ raw: [String: String]) throws -> CostLineInput {
        var form = CostLineInput()
        let method = try #require(raw["basis"])
        form.basis = MoveCostLineBasis(rawValue: method)
        #expect(MoveCostLineBasis.billingUnits.contains(form.basis))
        if let rule = raw["recording"] {
            form.recording = try #require(HourlyRecording(rawValue: rule))
        }
        form.rate = .init(low: raw["rateLow"] ?? "", high: raw["rateHigh"] ?? "")
        for key in form.fields {
            form.values[key] = raw[String(describing: key)]
        }
        return form
    }

    @Test func theDisplayLanguageCannotChangeTheRuleOrCost() throws {
        let file = try VectorFixtures.decode(File.self, fromVector: "worksheet-prices.json")
        #expect(file.examples.count == 16)
        var seen = Set<MoveCostLineBasis>()
        for example in file.examples {
            let input = try entry(example.input)
            let saved = input
            let cost = try input.calculate()
            seen.insert(input.basis)
            let rendered = cost.method(es)
            #expect(cost.method == cost.method(en))
            #expect([cost.cents.lowerBound, cost.cents.upperBound] == example.cents, "\(example.name)")
            for fragment in example.english {
                #expect(cost.method.contains(fragment), "\(example.name) · \(fragment) · \(cost.method)")
            }
            for fragment in example.spanish {
                #expect(rendered.contains(fragment), "\(example.name) · \(fragment) · \(rendered)")
            }
            #expect(!rendered.contains("{") && !cost.method.contains("{"))
            #expect(input == saved)
            let savedOption = try CostLineInput(cost.line).calculate()
            #expect(savedOption.line == cost.line)
            #expect(savedOption.method(es) == rendered)
            #expect(savedOption.cents == cost.cents)
            #expect(en.label(input.basis) == input.basis.label)
            #expect(es.label(input.basis) != input.basis.label && es.label(input.basis) != es(.badChoice))
            #expect(es.instructions(input.basis) != en.instructions(input.basis))
            for key in input.fields {
                #expect(es.field(key, input.basis) != en.field(key, input.basis))
                #expect(es.field(key, input.basis).contains("máximo") == key.optional)
            }
        }
        #expect(seen == Set(MoveCostLineBasis.billingUnits))
    }

    @Test func fieldProblemsAndPunctuationInTheChosenLanguage() throws {
        let file = try VectorFixtures.decode(File.self, fromVector: "worksheet-prices.json")
        #expect(file.rejects.count == 26)
        for row in file.rejects {
            let input = try entry(row.input)
            do {
                _ = try input.calculate()
                Issue.record("Accepted an unusable price \(row.input)")
            } catch {
                let notice = es.issue(error, input: input)
                #expect(notice.contains(row.warning), "\(row.input) · \(notice)")
                #expect(notice != en.issue(error, input: input))
            }
        }
        var missing = CostLineInput()
        missing.basis = .workerTime
        missing.rate.low = "50"
        missing.recording = .up
        do {
            _ = try missing.calculate()
            Issue.record("Accepted missing minutes")
        } catch {
            #expect(es.issue(error, input: missing).contains("trabajadores"))
        }
        for mode in HourlyRecording.allCases {
            #expect(en.recording(mode) == mode.label && en.help(mode) == mode.note)
            #expect(es.recording(mode) != mode.label && es.help(mode) != mode.note)
        }
        for phrase in RateWords.Phrase.allCases {
            #expect(!es(phrase).isEmpty && !en(phrase).isEmpty && phrase.url == nil)
        }
    }

    @Test func changingTheDisplayAndTheUnitAreDifferentDecisions() throws {
        var price = try entry([
            "basis": "worker_time", "recording": "up", "count": "3", "low": "100", "travelLow": "12", "minimum": "120",
            "increment": "15", "rateLow": "60",
        ])
        let first = try price.calculate()
        #expect(first.method(es).contains("3 trabajadores"))
        #expect(first.display == "$360.00")
        price.recording = .nearest
        #expect(price.values[.increment] == nil)
        let second = try price.calculate()
        #expect(second.cents == first.cents && second.shift?.recorded == 105...105)
        #expect(second.method(es).contains("105 min"))
        price.basis = .crewTime
        #expect(price.rate.low.isEmpty && price.values.isEmpty && price.recording == .unspecified)
        #expect(throws: CostError.amount) { try price.calculate() }
    }

    @Test func noWashingtonMileageAssumptionOnAnUnknownOrInterstateRoute() {
        let local = RateQuestions(.washington, miles: 55, words: es)
        let long = RateQuestions(.washington, miles: 56, words: es)
        #expect(local.note.contains("55 millas") && !local.note.contains("56 millas"))
        #expect(local.note.contains("cuarto de hora") && local.note.contains("autorización previa"))
        #expect(local.localTimeGuide != nil)
        #expect(long.note.contains("56 millas") && !long.note.contains("55 millas"))
        #expect(long.note.contains("peso") && long.localTimeGuide == nil)
        for miles: Int? in [nil, 0, -1, 100001] {
            let open = RateQuestions(.washington, miles: miles, words: es)
            #expect(open.note.contains("55 millas") && open.note.contains("56 millas"))
            #expect(open.note.contains("alquiler"))
            #expect(open.guide == local.guide && open.localTimeGuide == local.localTimeGuide)
        }
        for route: MoveRoute in [.interstate, .unknown, .otherState] {
            let answer = RateQuestions(route, miles: 55, words: es)
            #expect(!answer.note.contains("Washington") && !answer.note.contains("55"))
            #expect(answer.localTimeGuide == nil)
            #expect(answer.guide == RateQuestions(route).guide)
            #expect(answer.note.contains("FMCSA") == (route == .interstate))
        }
    }
}
