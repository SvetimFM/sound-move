import Foundation
import Testing

@testable import HomerDomain

@Suite struct InspectionTests {
    private let n = InspectionSamples.side
    private func samples(width: Int = 480, height: Int = 640, _ fn: (Int, Int) -> Int) throws -> InspectionSamples {
        var bytes: [UInt8] = []
        for y in 0..<n {
            for x in 0..<n { bytes.append(UInt8(clamping: fn(x, y))) }
        }
        return try #require(InspectionSamples(width: width, height: height, luma: bytes))
    }

    private func texture(_ x: Int, _ y: Int) -> Int {
        let coarse = ((x + 23) / 7 * 37 + (y + 33) / 9 * 87) % 74
        let fine = ((x + 11) * (y + 41) + (x + 9) * 13 + (y + 12) * 11) % 37
        return 63 + coarse + fine
    }
    private func compare(_ a: InspectionSamples, _ b: InspectionSamples) -> InspectionHint {
        PhotoInspection.compare(a, b, sameViewConfirmed: true)
    }

    @Test func positionAndShapeStayConsistentAcrossResolutions() throws {
        var view = InspectionFocus()
        let initial = try #require(view.crop(width: 108, height: 162))
        #expect(initial == .init(left: 0, top: 0, width: 108, height: 162))
        #expect(view.crop(width: 0, height: 10) == nil)
        #expect(view.crop(width: .max, height: 1) == nil)
        #expect(!view.canMove(.down))
        for area in InspectionArea.allCases {
            view.select(area)
            let crop = try #require(view.crop(width: 108, height: 162))
            #expect(view.area == area && view.zoom == .third)
            #expect(crop.width == 36 && crop.height == 54)
            #expect(crop.left == area.rawValue % 3 * 36)
            #expect(crop.top == area.rawValue / 3 * 54)
            for zoom in InspectionZoom.allCases {
                view.zoom = zoom
                for (w, h) in [(1, 1), (1, 83), (287, 149), (301, 454), (2048, 1536)] {
                    let rect = try #require(view.crop(width: w, height: h))
                    #expect(rect.width > 0 && rect.height > 0 && rect.left >= 0 && rect.top >= 0)
                    #expect(rect.left + rect.width <= w && rect.top + rect.height <= h)
                    #expect(abs(Double(rect.width) - Double(w) / Double(zoom.rawValue)) < 2.0)
                    #expect(abs(Double(rect.height) - Double(h) / Double(zoom.rawValue)) < 2.0)
                }
            }
        }
        view.reset()
        view.tap(x: .nan, y: 0.8)
        view.tap(x: 1, y: 1.001)
        #expect(view == InspectionFocus())
        view.tap(x: 0, y: 1)
        #expect(view.area == .bottomLeft && view.zoom == .close)
        #expect(!view.canMove(.left) && !view.canMove(.down))
        view.tap(x: 0.5, y: 0.5)
        view.tap(x: 0.5, y: 0.5)
        #expect(view.area == .bottomLeft && view.zoom == .fine)
        for direction in InspectionFocus.Direction.allCases {
            for _ in 0..<14 { view.move(direction) }
            #expect(!view.canMove(direction))
        }
        #expect(view.area == .bottomRight)
        let last = try #require(view.crop(width: 2033, height: 1517))
        #expect(last.left + last.width == 2033 && last.top + last.height == 1517)
    }

    @Test func needsExplicitConfirmationAndUsableViews() throws {
        let regular = try samples(texture)
        let other = try samples { x, y in (x * 47 + y * 29) % 198 + 25 }
        #expect(PhotoInspection.compare(regular, other, sameViewConfirmed: false) == .needsConfirmation)
        #expect(compare(regular, regular) == .sameSamples)
        #expect(compare(regular, other) == .poorMatch)
        #expect(try compare(regular, samples(width: 640, height: 480, texture)) == .differentShapes)
        #expect(try compare(regular, samples(width: 192, height: 256, texture)) == .tooLittleDetail)
        #expect(try compare(regular, samples { _, _ in 125 }) == .tooLittleDetail)
        #expect(try compare(regular, samples { x, y in texture(x, y) + 63 }) == .poorMatch)
        #expect(try compare(regular, samples { x, y in texture(x + 7, y) }) == .poorMatch)
        #expect(try compare(regular, samples { x, y in texture(y, n - 1 - x) }) == .poorMatch)
        let repeating = try samples { x, y in (x + y) % 2 == 1 ? 100 : 146 }
        let repeated = try samples { x, y in (x + y) % 2 == 1 ? 104 : 150 }
        #expect(compare(repeating, repeated) == .poorMatch)
        #expect(InspectionSamples(width: 720, height: 810, luma: []) == nil)
        #expect(InspectionSamples(width: 0, height: 810, luma: regular.luma) == nil)
    }

    @Test func movementExposureAndFineSpecksDoNotPresentAsAreas() throws {
        let base = try samples(texture)
        for dx in -3...3 {
            let shifted = try samples { x, y in
                let noise = (x * y) % 7 - 3
                let speck = x % 15 == 4 && y % 9 == 3
                return texture(x - dx, y + dx) + 15 + noise + (speck ? 77 : 0)
            }
            #expect(compare(base, shifted) == .noClearArea)
        }
        let soft = try samples { x, y in texture(x, y) + (x < 14 && y < 28 ? 9 : 0) }
        #expect(compare(base, soft) == .noClearArea)
        let crowded = try samples { x, y in
            (10...17).contains(x % 36) && (11...17).contains(y % 36) ? 205 : texture(x, y)
        }
        #expect(compare(base, crowded) == .poorMatch)
    }

    @Test(arguments: InspectionArea.allCases)
    func localChangeLeadsToTheRightPlace(_ area: InspectionArea) throws {
        let x0 = area.rawValue % 3 * 36 + 12
        let y0 = area.rawValue / 3 * 36 + 14
        let first = try samples(texture)
        let second = try samples { x, y in
            if (x0..<x0 + 9).contains(x) && (y0..<y0 + 6).contains(y) { return 222 }
            return texture(x - 2, y + 1) + 9
        }
        #expect(compare(first, second) == .inspect([area]))
    }
}
