import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Test func everyBandHasAWellFormedFloorAreaRange() {
    for band in HomeSizeBand.allCases {
        let area = band.floorArea
        #expect(area.lowSqFt > 0)
        #expect(area.highSqFt > area.lowSqFt)
        #expect(area.method == "size_band")
    }
}

@Test func bandsAreOrderedByIncreasingBedroomsAndFloorArea() {
    let order: [HomeSizeBand] = [.studio, .oneBedroom, .twoBedroom, .threeBedroom, .fourPlusBedroom]
    for index in 1..<order.count {
        #expect(order[index].bedrooms > order[index - 1].bedrooms)
        #expect(order[index].floorArea.lowSqFt > order[index - 1].floorArea.lowSqFt)
    }
}

@Test func theTopBandIsRecordedAsFourBedrooms() {
    #expect(HomeSizeBand.fourPlusBedroom.bedrooms == 4)
}

@Test func studioIsRecordedAsZeroBedrooms() {
    #expect(HomeSizeBand.studio.bedrooms == 0)
}
