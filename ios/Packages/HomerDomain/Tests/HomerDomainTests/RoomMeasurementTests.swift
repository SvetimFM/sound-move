import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

struct RoomMeasurementTests {
    private let us = Locale(identifier: "en_US")
    private let table = RoomPlanObject(category: .table, widthFt: 5.5, lengthFt: 2.8,
                                       heightFt: 2.4, confidence: .high)

    @Test func B2897ReadFurnitureInOriginalAxisOrder() {
        let original = RoomMeasurement.feet.object(table, locale: us)
        #expect(original.value == "5.5 × 2.8 × 2.4 ft")
        #expect(original.spoken == "5.5 feet wide, 2.8 feet deep, 2.4 feet high")
        let tape = RoomMeasurement.inches.object(table, locale: us)
        #expect(tape.value == "66 × 33.6 × 28.8 in")
        #expect(tape.spoken == "66 inches wide, 33.6 inches deep, 28.8 inches high")
        let metric = RoomMeasurement.centimeters.object(table, locale: us)
        #expect(metric.value == "168 × 85 × 73 cm")
        #expect(metric.spoken == "168 centimeters wide, 85 centimeters deep, 73 centimeters high")
        #expect(RoomMeasurement.confidence(table) == "High confidence in object type")
    }

    @Test func B2898KeepANarrowSideFirstAndRespectTheDecimalSeparator() {
        let chair = RoomPlanObject(category: .chair, widthFt: 1, lengthFt: 1.7, heightFt: 2.8, confidence: .low)
        let feet = RoomMeasurement.feet.object(chair, locale: us)
        #expect(feet.spoken == "1 foot wide, 1.7 feet deep, 2.8 feet high")
        let tape = RoomMeasurement.inches.object(chair, locale: Locale(identifier: "es_ES"))
        #expect(tape.value == "12 × 20,4 × 33,6 in")
        #expect(tape.spoken == "12 inches wide, 20,4 inches deep, 33,6 inches high")
        #expect(RoomMeasurement.confidence(chair) == "Low confidence in object type")
    }

    @Test func B2899DoNotUseFloorLengthForAnOpeningHeight() {
        let room = RoomPlanDimensions(widthFt: 10.5, lengthFt: 19.9, wallHeightFt: 8)
        let door = RoomPlanSurface(kind: .door, widthFt: 2.9, heightFt: 6.7)
        let tape = RoomMeasurement.inches
        #expect(tape.floor(room, locale: us).value == "126 × 238.8 in")
        #expect(tape.floor(room, locale: us).spoken == "126 inches wide, 238.8 inches long")
        #expect(tape.tallestWall(room, locale: us).value == "96 in")
        #expect(tape.tallestWall(room, locale: us).spoken == "96 inches high")
        #expect(tape.surface(door, locale: us).value == "34.8 × 80.4 in")
        #expect(tape.surface(door, locale: us).spoken == "34.8 inches wide, 80.4 inches high")
        #expect(RoomMeasurement.centimeters.surface(door, locale: us).value == "88 × 204 cm")
    }

    @Test func B2900MissingOrTinyAxesNeverReadAsZeroClearance() {
        for unknown in [0, -1, .infinity, .nan, 201] as [Double] {
            let face = RoomPlanSurface(kind: .opening, widthFt: unknown, heightFt: 0.002)
            let metric = RoomMeasurement.centimeters.surface(face, locale: us)
            #expect(metric.value == "— × <1 cm")
            #expect(metric.spoken == "width unavailable, less than 1 centimeter high")
            let small = RoomMeasurement.inches.surface(face, locale: us)
            #expect(small.value == "— × <0.1 in")
            #expect(small.spoken == "width unavailable, less than 0.1 inches high")
        }
        let wall = RoomPlanSurface(kind: .wall, widthFt: 200, heightFt: 0.1)
        #expect(RoomMeasurement.inches.surface(wall, locale: us).value == "2,400 × 1.2 in")
        #expect(RoomMeasurement.centimeters.surface(wall, locale: us).value == "6,096 × 3 cm")
    }

    @Test func B2901EveryRecordedTenthGoesDirectlyToTheTape() {
        // Compare all 2,000 possible positive widths using integer arithmetic.
        // Centimeters per tenth of a foot = 3048 / 1000. No converted figure
        // feeds a later display and an object-type rank never changes a length.
        for tenth in 1...2000 {
            let wall = RoomPlanSurface(kind: .wall, widthFt: Double(tenth) / 10, heightFt: 3)
            let inches = RoomMeasurement.inches.surface(wall, locale: us)
            let centimeters = RoomMeasurement.centimeters.surface(wall, locale: us)
            let tenthsOfInch = tenth * 12
            let fraction = tenthsOfInch % 10
            let whole = (tenthsOfInch / 10).formatted(.number.locale(us))
            let wantInches = fraction == 0 ? whole : "\(whole).\(fraction)"
            let wantCentimeters = ((tenth * 3048 + 500) / 1000).formatted(.number.locale(us))
            #expect(inches.value == "\(wantInches) × 36 in")
            #expect(centimeters.value == "\(wantCentimeters) × 91 cm")
        }
    }

    @Test func B2902ConversionsCannotChangeWhatWeKeep() throws {
        var survey = RoomSurvey(.init(
            floor: .init(widthM: 5.5, lengthM: 8),
            surfaces: [.init(kind: .opening, widthM: 1.4, heightM: 2.1)],
            objects: [
                .init(category: "chair", widthM: 0.62, lengthM: 0.59, heightM: 1, confidence: .medium),
                .init(category: "table", widthM: 1.81, lengthM: 0.79, heightM: 0.8, confidence: .high),
            ]))
        survey.select(0, included: false)
        for keep in [false, true] {
            survey.keepLayout(keep)
            let before = try #require(survey.chosenSummary)
            let first = RoomMeasurement.feet.object(before.objects[0], locale: us)
            for _ in 0..<20 {
                for unit in RoomMeasurement.allCases {
                    for line in survey.lines { _ = unit.object(line.object, locale: us) }
                    if let room = survey.dimensions { _ = unit.floor(room, locale: us) }
                    for face in survey.surfaces { _ = unit.surface(face, locale: us) }
                }
            }
            let after = try #require(survey.chosenSummary)
            #expect(after == before)
            #expect(after.objects.count == 1)
            #expect(after.objects[0].category == .table)
            #expect(after.surfaces.isEmpty == !keep)
            #expect(RoomMeasurement.feet.object(after.objects[0], locale: us) == first)
            #expect(survey.selected == [1])
        }
    }
}
