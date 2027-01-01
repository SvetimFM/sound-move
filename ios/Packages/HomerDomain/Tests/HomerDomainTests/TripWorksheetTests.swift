import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct TripWorksheetTests {
    private struct Example: Decodable {
        var name: String
        var input: Input
        var result: Expected?
        var error: String?
        struct Input: Decodable {
            let loads: String?
            let returnAfter: Bool?
            let differentReturn: Bool?
            let miles, minutes, backMiles, backMinutes, handling, extraMiles, extraMinutes: [String]?
            let available: String?
            private func pair(_ input: [String]?) -> TripWorksheet.Pair {
                guard let input, input.count == 2 else { return .init() }
                return .init(input[0], input[1])
            }
            var draft: TripWorksheet {
                var item = TripWorksheet()
                item.loads = loads ?? item.loads
                item.returnAfter = returnAfter ?? false
                item.differentReturn = differentReturn ?? false
                item.miles = pair(miles)
                item.minutes = pair(minutes)
                item.backMiles = pair(backMiles)
                item.backMinutes = pair(backMinutes)
                item.handling = pair(handling)
                item.extraMiles = pair(extraMiles)
                item.extraMinutes = pair(extraMinutes)
                item.available = available ?? ""
                return item
            }
        }
        struct Expected: Decodable {
            let returns: Int
            let sameReturn: Bool
            let mileage, driving, elapsed: [Int]?
            let status: String
        }
    }

    @Test func compareEveryPatternOfMissingTimeToAnIndependentSum() throws {
        for loads in 1...4 {
            for last in [false, true] {
                let drives = loads * 2 - 1 + (last ? 1 : 0)
                for part in 0...7 {
                    var trip = TripWorksheet()
                    trip.loads = String(loads)
                    trip.returnAfter = last
                    trip.miles = .init("5")
                    var counted = 0
                    if part & 1 > 0 {
                        trip.minutes = .init("13")
                        counted += drives * 13
                    }
                    if part & 2 > 0 {
                        trip.handling = .init("27")
                        counted += loads * 27
                    }
                    if part & 4 > 0 {
                        trip.extraMinutes = .init("7")
                        counted += 7
                    }
                    let limits: [Int?] = [nil, 1, max(1, counted - 1), max(1, counted), counted + 1, 999]
                    for limit in limits {
                        trip.available = limit.map { String($0) } ?? ""
                        let result = try trip.calculate()
                        let missed = limit.map { counted > $0 } ?? false
                        let expected: TripReview.Status =
                            missed ? .over : part < 7 ? .incomplete : limit == nil ? .noLimit : .within
                        #expect(result.status == expected)
                        #expect(result.elapsed?.low == (counted == 0 ? nil : counted))
                        #expect(result.driving?.low == (part & 1 > 0 ? drives * 13 : nil))
                        #expect(result.mileage?.low == 5 * drives)
                        if missed, let limit {
                            #expect(result.margin()?.contains("\(counted-limit) min") == true)
                        } else if part < 7 || limit == nil {
                            #expect(result.margin() == nil)
                        }
                    }
                }
            }
        }
    }

    @Test func timeBeforeDrivingAndWhenTheRangeStraddlesTheWindow() throws {
        var trip = TripWorksheet()
        trip.loads = "2"
        trip.miles = .init("11")
        trip.handling = .init("45", "55")
        trip.extraMinutes = .init("30")
        trip.available = "90"
        let es = TripWords(spanish: true)
        let first = try trip.calculate()
        #expect(first.elapsed?.duration(es) == "2 h–2 h 20 min")
        #expect(first.mileage?.text == "33")
        #expect(first.driving == nil && first.handling?.text == "90–110")
        #expect(first.extra?.text == "30")
        #expect(first.margin(es) == "Ya faltan al menos 30 min.")
        #expect(first.detail(es) == "2 viajes con carga · 1 regreso")
        #expect(first.status.message(es).contains("supera el disponible"))
        #expect(first.explanation(es).contains("conducción"))
        #expect(first.missing == ["driving minutes"])
        trip.available = "145"
        #expect(try trip.calculate().margin(es) == nil)
        trip.minutes = .init("10", "20")
        for (limit, expected, english, spanish) in [
            ("145", TripReview.Status.over, "Time short · 5–55 min.", "Tiempo que falta · 5–55 min."),
            (
                "150", .tight, "Shortest estimate · no time to spare. Longest estimate · 50 min short.",
                "Estimación más corta · sin margen. Estimación más larga · 50 min de más."
            ),
            (
                "180", .tight, "Shortest estimate · 30 min to spare. Longest estimate · 20 min short.",
                "Estimación más corta · 30 min de margen. Estimación más larga · 20 min de más."
            ),
            (
                "200", .within, "Shortest estimate · 50 min to spare. Longest estimate · no time to spare.",
                "Estimación más corta · 50 min de margen. Estimación más larga · sin margen."
            ),
            ("220", .within, "Time to spare · 20–70 min.", "Tiempo sobrante · 20–70 min."),
        ] {
            trip.available = limit
            let example = try trip.calculate()
            #expect(example.status == expected)
            #expect(example.margin() == english)
            #expect(example.margin(es) == spanish)
        }
        trip.handling = .init("45")
        trip.minutes = .init("10")
        trip.available = "150"
        #expect(try trip.calculate().margin(es) == "No queda margen.")
        trip.available = ""
        #expect(try trip.calculate().margin(es) == nil)
        let messages: [TripProblem] = [
            .loads, .distance, .time, .available, .backwards, .returnMissing, .noOutward, .tooFar, .noRoad,
        ]
        for trouble in messages {
            #expect(trouble.errorDescription == trouble.message(TripWords()))
            #expect(trouble.message(es) != trouble.errorDescription)
        }
        for word in TripWords.Phrase.allCases {
            #expect(!es(word).isEmpty && !TripWords()(word).isEmpty && word.url == nil)
        }
    }


    @Test func verifyAllGuideTrips() throws {
        let cases = try VectorFixtures.decode([Example].self, fromVector: "trip-planning.json")
        #expect(cases.count >= 65)
        func pair(_ band: TripBand?) -> [Int]? { band.map { [$0.low, $0.high] } }
        for row in cases {
            let trip = row.input.draft
            do {
                let result = try trip.calculate()
                let expected = try #require(row.result, "\(row.name)")
                #expect(row.error == nil, "\(row.name)")
                #expect(expected.returns == result.returns, "\(row.name)")
                #expect(expected.sameReturn == result.sameReturn, "\(row.name)")
                #expect(expected.mileage == pair(result.mileage), "\(row.name)")
                #expect(expected.driving == pair(result.driving), "\(row.name)")
                #expect(expected.elapsed == pair(result.elapsed), "\(row.name)")
                #expect(expected.status == result.status.rawValue, "\(row.name)")
                #expect(!result.basis.isEmpty && !result.status.message.isEmpty && result.car == nil)
                #expect(result.returns > 0 ? trip.showsReturn : !trip.showsReturn)
                if result.status == .incomplete { #expect(!result.explanation.isEmpty) }
                if result.sameReturn { #expect(result.explanation.contains("outbound")) }
            } catch let problem as TripProblem {
                #expect(problem.rawValue == row.error, "\(row.name)")
                #expect(problem.errorDescription?.isEmpty == false)
            }
        }
    }

    @Test func carResultsAreTemporaryOutwardRoundedAndHaveAnIndependentBasis() throws {
        var trip = TripWorksheet()
        trip.loads = "2"
        trip.miles = .init("10")
        trip.minutes = .init("25")
        trip.handling = .init("25", "30")
        trip.extraMinutes = .init("5")
        trip.available = "130"
        let original = try trip.calculate()
        #expect(original.status == .tight)
        #expect(original.elapsed?.duration == "2 hr 10 min–2 hr 20 min")
        let car = try CarRoutes([
            (meters: 1609.344 * 12.02, seconds: 1799, tolls: false),
            (meters: 1609.344 * 11.9, seconds: 1800.1, tolls: true),
        ])
        #expect(car.hasTolls && car.count == 2 && car.basis.contains("Apple Maps"))
        let preview = try trip.calculate(using: car)
        #expect(preview.mileage?.text == "33–39")
        #expect(preview.driving?.text == "87–93")
        #expect(preview.elapsed?.duration == "2 hr 22 min–2 hr 38 min")
        #expect(preview.status == .over)
        #expect(preview.car == car)
        #expect(try trip.calculate() == original)
        let short = try CarRoutes([(meters: 22, seconds: 36, tolls: false)])
        #expect(short.minutes.text == "0–1" && short.miles.text == "0–1")
        let one = try CarRoutes([(meters: 1609.344, seconds: 3600, tolls: false)])
        #expect(one.minutes.duration == "1 hr" && !one.hasTolls)
        #expect(one.miles.text == "1")
        let longest = try CarRoutes([(meters: 16_093_440, seconds: 2_592_000, tolls: false)])
        #expect(longest.miles.high == 10000)
        #expect(longest.minutes.high == 43200)
    }

    @Test func noCarEstimateFromEmptyInvalidOrExcessiveMeasurements() {
        #expect(throws: TripProblem.noRoad) { try CarRoutes([]) }
        for bad in [Double.infinity, -Double.infinity, Double.nan, 0, -1, 16_093_441] {
            #expect(throws: TripProblem.noRoad) { try CarRoutes([(bad, 61, false)]) }
            #expect(throws: TripProblem.noRoad) { try CarRoutes([(21, 61, true), (21, bad, false)]) }
        }
        #expect(throws: TripProblem.noRoad) { try CarRoutes([(10, 2_592_001, false)]) }
    }

    @Test func oneVehicleAlwaysMakesOneReturnBetweenSuccessiveLoads() throws {
        for loads in 1...20 {
            for finalReturn in [true, false] {
                var trip = TripWorksheet()
                trip.loads = String(loads)
                trip.returnAfter = finalReturn
                trip.differentReturn = true
                trip.minutes = .init("1", "9")
                trip.backMinutes = .init("2", "8")
                trip.handling = .init("3", "7")
                trip.extraMinutes = .init("4", "6")
                let total = try trip.calculate()
                let back = loads - (finalReturn ? 0 : 1)
                #expect(total.returns == back)
                #expect(total.elapsed?.low == 4 * loads + 2 * back + 4)
                #expect(total.elapsed?.high == 16 * loads + 8 * back + 6)
                #expect(total.mileage == nil)
            }
        }
    }
}
