import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct MethodChoiceTests {
    private struct Example: Decodable {
        struct Price: Decodable {
            let method: String?
            let low: Int?
            let high: Int?

            var row: MethodPrice {
                let range = low.flatMap { left in high.map { left...$0 } }
                return .init(
                    id: UUID(), method: method.map(MovePlanSelectedMethod.init(rawValue:)), name: "Reviewed sheet",
                    amount: range, gap: range == nil ? "Missing a check" : nil)
            }
        }
        let name: String
        let priority: String?
        let packing: String?
        let canDrive: Bool?
        let vehicle: Bool?
        let placement: Bool?
        let hiredLoading: Bool?
        let firmDays: Bool?
        let prices: [Price]?
        let budget: String?
        let changed: Bool?
        let warning: Bool?
        let daysOpen: Bool?
        let reason: String
        let focus: String?
        let limit: String?
    }

    @Test func decisionsMatchOfflineExamplesAndDoNotDependOnWorksheetOrder() throws {
        let cases = try VectorFixtures.decode([Example].self, fromVector: "moving-methods.json")
        #expect(cases.count >= 35)
        for row in cases {
            let answers = MethodAnswers(
                priority: .init(rawValue: row.priority ?? "cost"),
                packing: .init(rawValue: row.packing ?? "household"),
                canDrive: row.canDrive, vehicle: row.vehicle,
                placement: row.placement, hiredLoading: row.hiredLoading,
                firmDays: row.firmDays, budgetText: row.budget ?? "")
            let prices = (row.prices ?? []).map(\.row)
            for data in [prices, Array(prices.reversed())] {
                let advice = MethodComparison(
                    answers, prices: data, changed: row.changed ?? false,
                    accessLimited: false, needsDays: row.daysOpen ?? false,
                    warnings: row.warning == true ? ["Phone mismatch"] : [])
                #expect(advice.reason.rawValue == row.reason, "\(row.name)")
                #expect(advice.focus?.rawValue == row.focus, "\(row.name)")
                #expect(advice.options.count == 4)
                #expect(!advice.explanation.isEmpty && !advice.title.isEmpty)
                if let limit = row.limit {
                    let truck = try #require(advice.options.first { $0.id == .rental })
                    #expect(truck.limit.rawValue == limit, "\(row.name)")
                }
                if row.changed == true {
                    #expect(advice.options.allSatisfy { $0.range == nil })
                    #expect(advice.options.flatMap(\.prices).allSatisfy { $0.amount == nil })
                }
            }
        }
    }

    @Test func allPracticalLimitsRemainVisibleWithoutAFalsePriceWinner() {
        let values: [Bool?] = [nil, true, false]
        var count = 0
        for drive in values {
            for car in values {
                for space in values {
                    for labor in values {
                        for dates in values {
                            let input = MethodAnswers(
                                canDrive: drive, vehicle: car, placement: space,
                                hiredLoading: labor, firmDays: dates)
                            let result = MethodComparison(
                                input, prices: [], changed: false, accessLimited: true,
                                needsDays: true, warnings: [])
                            let each = result.options
                            #expect(each.map(\.id) == [.professional, .container, .rental, .selfMove])
                            #expect(
                                each.map(\.available) == [
                                    true, space != false, drive != false, drive != false && car != false,
                                ])
                            #expect(each.allSatisfy { !$0.work.isEmpty && !$0.checks.isEmpty && $0.range == nil })
                            #expect(each[1].unknown.isEmpty == (space != nil))
                            #expect(each[2].unknown.isEmpty == (drive != nil))
                            #expect(each[3].unknown.isEmpty == (drive != nil && car != nil))
                            #expect(result.reason != .prices)
                            #expect(result.hasOpenDays == (dates == true))
                            count += 1
                        }
                    }
                }
            }
        }
        #expect(count == 243)
    }

    @Test func absentLegacyAnswersAndAConfirmedZeroLimitAreDifferent() throws {
        let id = UUID()
        let legacy = """
            {"type":"move.plan_selected","moveId":"\(id.uuidString)","method":"rental",
             "packing":"household","priority":"cost","offerId":null}
            """
        let old = try HomerJSON.decoder.decode(MovePlanSelected.self, from: Data(legacy.utf8))
        try old.validate()
        #expect(old.preferences == nil)
        #expect(try MethodAnswers().checkedLimit() == nil)
        #expect(try MethodAnswers(budgetText: "$0.00").checkedLimit()?.amountCents == 0)
        #expect(throws: MoveInputError.price) { try MethodAnswers(budgetText: "$0.005").checkedLimit() }
        #expect(!MethodAnswers(budgetText: "10,000,000").budgetIsValid)
    }
}
