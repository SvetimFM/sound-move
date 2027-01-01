import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct CostCalculationTests {
    private struct Examples: Decodable {
        struct Sample: Decodable {
            let name: String
            let lines: [String]
            let low: Int?
            let high: Int?
        }
        let rates: [String: MoveCostLine]
        let cases: [Sample]
    }

    @Test func rationalAmountsAndRejectionsSharedWithOfflineGuide() throws {
        try compare("moving-costs.json", count: 56)
    }

    @Test func allHourlyRulesWithIndependentlyCalculatedShifts() throws {
        try compare("hourly-recording.json", count: 127)
    }

    private func compare(_ file: String, count: Int) throws {
        let data = try VectorFixtures.decode(Examples.self, fromVector: file)
        #expect(data.cases.count >= count)
        for row in data.cases {
            let lines = try row.lines.map { try #require(data.rates[$0]) }
            if let low = row.low, let high = row.high {
                let amounts = try lines.map(CostCalculation.init)
                for amount in amounts {
                    let restored = try CostLineInput(amount.line).calculate()
                    #expect(restored.line == amount.line && restored.method == amount.method, "\(row.name)")
                    #expect(!restored.display.isEmpty)
                }
                let expected = low...high
                #expect(try CostCalculation.total(amounts) == expected, "\(row.name)")
                #expect(try CostCalculation.total(amounts.reversed()) == expected, "\(row.name)")
            } else {
                #expect(throws: CostError.self, "\(row.name)") {
                    try CostCalculation.total(lines.map(CostCalculation.init))
                }
            }
        }
    }

    @Test func onlyRatesOfTheSelectedKindSurviveEditing() throws {
        var input = CostLineInput()
        #expect(throws: CostError.amount) { try input.calculate() }
        input.rate.low = "25"
        input.basis = .workerTime
        #expect(input.rate.low.isEmpty)
        input.recording = .up
        input.rate.low = "55.00"
        input.values = [.count: "2", .low: "61", .minimum: "120", .increment: "15"]
        #expect(throws: MoveInputError.required) { try input.calculate() }
        input.values[.travelLow] = "0"
        let shift = try input.calculate()
        #expect(shift.cents == 22000...22000)
        #expect(shift.method.contains("120") && shift.method.contains("2 workers"))
        input.values[.high] = "61.5"
        #expect(throws: CostError.whole) { try input.calculate() }
        input.basis = .mile
        #expect(input.values.isEmpty && input.rate.low.isEmpty)
        input.values = [.low: "35", .high: "52", .allowance: "20"]
        input.rate = .init(low: "$1.19", high: "1.25")
        #expect(try input.calculate().cents == 1785...4000)
        input.values[.high] = "9e7"
        #expect(throws: CostError.whole) { try input.calculate() }
    }

    @Test func recordingIsAnExplicitIndependentChoice() throws {
        var input = CostLineInput()
        input.basis = .crewTime
        input.rate.low = "180"
        input.values = [.low: "61", .travelLow: "0", .minimum: "60"]
        #expect(throws: CostError.recording) { try input.calculate() }
        #expect(MoveCostLineBasis.billingUnits.count == 8)
        for (rule, minutes) in [(HourlyRecording.minute, 61), (.nearest, 60), (.up, 75)] {
            input.recording = rule
            #expect(input.fields.contains(.increment) == (rule == .up))
            if rule == .up {
                #expect(throws: MoveInputError.required) { try input.calculate() }
                input.values[.increment] = "15"
            }
            let result = try input.calculate()
            #expect(result.cents == (300 * minutes)...(300 * minutes))
            #expect(result.shift?.recording == rule)
            #expect(result.shift?.billed == minutes...minutes)
            #expect(CostLineInput(result.line).recording == rule)
            #expect(result.method.contains("\(minutes) billed min"))
        }
        input.recording = .nearest
        #expect(input.values[.increment] == nil)
        input.values[.increment] = "10"
        #expect(throws: CostError.fields) { try input.calculate() }
        input.recording = .up
        #expect(throws: MoveInputError.required) { try input.calculate() }
        input.values[.increment] = "1"
        #expect(throws: CostError.recording) { try input.calculate() }
        input.basis = .workerTime
        #expect(input.recording == .unspecified && input.values.isEmpty && input.rate.low.isEmpty)
    }

    @Test func askOnlyForTheRouteAndBillingDistanceActuallyReported() {
        let general = RateQuestions(.washington)
        #expect(general.note.contains("55") && general.note.contains("56"))
        #expect(general.guide?.host == "www.utc.wa.gov")
        let short = RateQuestions(.washington, miles: 55)
        #expect(short.localTimeGuide?.path == "/MovingCompanies")
        #expect(short.note.contains("nearest 15") && short.note.contains("overtime"))
        #expect(short.note.contains("hourly") && !short.note.contains("weight"))
        let long = RateQuestions(.washington, miles: 56)
        #expect(long.localTimeGuide == nil)
        #expect(long.note.contains("weight") && !long.note.contains("hourly"))
        #expect(RateQuestions(.interstate, miles: 12).guide == MoveRoute.federalGuide)
        for route in [MoveRoute.interstate, .unknown, .otherState] {
            let q = RateQuestions(route, miles: 45)
            #expect(q.localTimeGuide == nil)
            #expect(!q.note.contains("Washington") && !q.note.contains("55"))
            if route != .interstate { #expect(q.guide == nil) }
        }
    }
}
