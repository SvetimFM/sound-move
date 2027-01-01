import Foundation
import HomerDomain
import Testing

@Suite struct UtilityReviewTests {
    @Test func twoHomesAndFourIndependentQuestions() throws {
        var n = 0
        typealias W = UtilityWords.Phrase
        for home in UtilityHome.allCases {
            let blank = UtilityReview(home)
            #expect(
                blank.electric == .unsure && blank.water == .unsure && blank.payer == .unsure && blank.role == .unsure)
            #expect(blank.steps.links.isEmpty)
            for role in UtilityReview.Role.allCases {
                for power in UtilityReview.Electric.allCases {
                    for payer in UtilityReview.Payer.allCases {
                        for water in UtilityReview.Water.allCases {
                            var review = UtilityReview(home)
                            review.role = role
                            review.electric = power
                            review.water = water
                            review.payer = payer
                            let steps = review.steps
                            let city = power == .cityLight || water == .spu
                            #expect(steps.ask == [home == .old ? .askOld : .askNew])
                            #expect(steps.power.count == 2)
                            #expect(steps.power.contains(.othersAccount) == (payer == .shared))
                            #expect(steps.power.contains(.findPayer) == (payer == .unsure))
                            #expect(steps.power.contains(.endDirect) == (payer == .direct && home == .old))
                            #expect(steps.power.contains(.startDirect) == (payer == .direct && home == .new))
                            #expect(steps.power.contains(.reportPower) == (power == .cityLight))
                            #expect(steps.water.contains(.tenantWater) == (water == .spu && role == .renter))
                            #expect(steps.water.contains(.ownerWater) == (water == .spu && role == .owner))
                            #expect(steps.water.contains(.unsureWater) == (water == .spu && role == .unsure))
                            #expect(
                                steps.water.contains(.tenantOld) == (water == .spu && role == .renter && home == .old))
                            #expect(
                                steps.water.contains(.ownerNew) == (water == .spu && role == .owner && home == .new))
                            #expect(steps.links.contains(.ownerSource) == (water == .spu))
                            #expect(steps.links.contains(.electricitySource) == (power == .cityLight))
                            #expect(
                                steps.links.contains(.cityPortal) == city && steps.links.contains(.movingSource) == city
                            )
                            for lang in [false, true] {
                                let words = UtilityWords(spanish: lang)
                                let text = (steps.ask + steps.power + steps.water).map { words[$0] }.joined(
                                    separator: " ")
                                #expect(text.contains("10") == (power == .cityLight))
                                #expect(!text.contains("http") && !text.contains("206-"))
                                #expect(words[.pause].contains("City Light"))
                            }
                            n += 1
                        }
                    }
                }
            }
        }
        #expect(n == 162)
        #expect(UtilityWords.phone == "206-684-3000")
        let links = W.allCases.compactMap { UtilityWords.link($0) }
        #expect(links.count == 6)
        for value in links {
            #expect(
                value.scheme == "https"
                    && ["seattle.gov", "www.seattle.gov", "myutilities.seattle.gov"].contains(value.host ?? ""))
            #expect(value.query == nil && value.fragment == nil && value.user == nil && value.password == nil)
        }
    }
}
