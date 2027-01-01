import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct StreetReviewTests {
    private struct Cases: Decodable {
        struct Path: Decodable {
            let city, equipment, space, path: String
            let clock: String?
        }
        struct Minute: Decodable {
            let day, reminder: CalendarDate
            let time: String
            let instant: Double?
            let post, application: String?
        }
        let paths: [Path]
        let minutes: [Minute]
    }
    private var cases: Cases {
        get throws { try VectorFixtures.decode(Cases.self, fromVector: "seattle-curb.json") }
    }

    @Test func everyChoiceRoutesToCityInstructionsOrAnOpenQuestion() throws {
        let paths = try cases.paths
        #expect(paths.count == 75)
        var observed = Set<StreetReview.Path>()
        for row in paths {
            let request = StreetReview(
                city: try #require(.init(rawValue: row.city)),
                equipment: try #require(.init(rawValue: row.equipment)),
                space: try #require(.init(rawValue: row.space)))
            let route = request.path
            observed.insert(route)
            let plan = route.plan
            #expect(route.rawValue == row.path)
            #expect(plan.clock?.rawValue == row.clock)
            if row.city != "inside" || ["unsure", "restricted", "offStreet"].contains(row.space) {
                #expect(plan.clock == nil)
            }
            if row.space == "paid" { #expect(!plan.steps.contains(.freeSigns)) }
            if row.equipment == "car" { #expect(!plan.steps.contains(.permitTruck)) }
            for key in plan.calls { #expect(StreetWords.number(key)?.hasPrefix("206-684-") == true) }
            for key in plan.links { #expect(StreetWords.link(key)?.scheme == "https") }
            #expect(!plan.steps.isEmpty)
        }
        #expect(observed == Set(StreetReview.Path.allCases))
        for key in StreetWords.Phrase.allCases {
            let en = StreetWords()[key]
            let es = StreetWords(spanish: true)[key]
            #expect(!en.isEmpty && !es.isEmpty && en != es)
        }
        #expect(StreetWords.link(.zoneGuide) == MoveRoute.seattleParking)
        #expect(StreetWords.link(.containerGuide) == MoveRoute.seattleContainer)
    }

    @Test func elapsedHoursInSeattleRegardlessOfDeviceClock() throws {
        let rows = try cases.minutes
        #expect(rows.count == 27)
        for row in rows {
            #expect(StreetReview.signReminder(row.day) == row.reminder)
            for clock in StreetReview.Clock.allCases {
                guard let stamp = row.instant else {
                    let result = StreetReview.timing(clock, day: row.day, time: row.time, now: .distantPast)
                    #expect(result.status == .clockError && result.localStart == nil && result.application == nil)
                    continue
                }
                for (delta, state): (Double, StreetWords.Phrase?) in [
                    (259201, nil), (259200, .tight), (259199, .tight), (86401, .tight),
                    (86400, .callNow), (86399, .callNow), (1, .callNow), (0, .passed), (-1, .passed),
                ] {
                    let result = StreetReview.timing(
                        clock, day: row.day, time: row.time, now: Date(timeIntervalSince1970: stamp - delta))
                    #expect(result.status == (clock == .zone && state == .tight ? nil : state))
                    #expect(result.localStart == "\(row.day) \(row.time)")
                    #expect(result.postTarget == (clock == .zone ? nil : row.post))
                    #expect(result.application == row.application)
                }
            }
        }
    }

    @Test func noGuessForAnInvalidOrMissingStart() {
        let day = CalendarDate(year: 2027, month: 6, day: 1)
        #expect(StreetReview.timing(.box, day: nil, time: "", now: Date()).status == .datesOpen)
        #expect(StreetReview.timing(.box, day: nil, time: "08:00", now: Date()).status == .clockError)
        for time in ["", "1:02", "24:00", "00:60", "01:02:03", "०८:००", "08:01 ", "08-00"] {
            #expect(StreetReview.timing(.zone, day: day, time: time, now: Date()).status == .clockError)
        }
        #expect(
            StreetReview.timing(.box, day: .init(year: 2027, month: 2, day: 29), time: "08:00", now: Date()).status
                == .clockError)
        #expect(StreetReview.signReminder(nil) == nil)
        #expect(StreetReview.entry("0800") == "08:00")
        #expect(StreetReview.entry("8:00") == "8:00")
        #expect(StreetReview.entry("23:45") == "23:45")
    }
}
