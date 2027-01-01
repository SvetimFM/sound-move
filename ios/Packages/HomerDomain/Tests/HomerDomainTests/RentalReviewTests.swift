import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct RentalReviewTests {
    private func bytes() throws -> Data {
        try VectorFixtures.load("schemas/fixtures/SeattleRentalFile/apartment.json")
    }
    private func walk(
        _ areas: [RentalArea], day: CalendarDate? = nil, room: RentalWalkRoom = .bedroom,
        number: Int = 1, region: RentalWalkRegion = .unsure, home: RentalWalkHome = .leaving
    ) -> RentalWalk {
        .init(
            home: home, region: region, deposit: .unsure, checklist: .unsure, keys: .unsure, room: room, number: number,
            observedOn: day, areas: areas)
    }
    private func line(
        _ status: RentalAreaCondition = .clear, part: RentalAreaPart = .floor,
        concerns: [RentalConcern] = [], detail: String? = nil, photo: Bool = false
    ) -> RentalArea {
        .init(part: part, condition: status, concerns: concerns, detail: detail, hasPhoto: photo)
    }
    private struct TextCases: Decodable {
        let allow: [String]
        let refuse: [String]
    }

    @Test func portablePrivacyCases() throws {
        let rows = try VectorFixtures.decode(TextCases.self, fromVector: "rental-areas.json")
        #expect(!rows.allow.isEmpty && rows.refuse.count > 45)
        for text in rows.allow {
            #expect(RentalArea.acceptsDescription(text))
            #expect(line(.concern, concerns: [.other], detail: text).issue == nil)
        }
        for text in rows.refuse {
            #expect(!RentalArea.acceptsDescription(text))
            #expect(line(.blocked, detail: text).issue == .privateText)
        }
    }

    @Test func noFindingIsInferredFromBlankBlockedAbsentOrAPhoto() throws {
        let file = try SeattleFile(data: bytes())
        let first = try #require(file.walks.first?.walk)
        let result = first.summary
        #expect(result.observed == 2 && result.concerns == 1 && result.blocked == 1)
        #expect(result.absent == 1 && result.photos == 1)
        #expect(result.open == [.ceiling, .doors, .water, .appliances, .fixtures, .furniture, .other])
        let remaining = try #require(file.walks.last?.walk)
        #expect(remaining.observedOn == nil && remaining.summary.open.count == 10)
        #expect(first.home != remaining.home && first.number == remaining.number)
        #expect(walk([]).issue == .pickArea)
        let some = walk([line(.blocked, photo: true), line(.absent, part: .water)])
        #expect(some.summary.observed == 0 && some.issue == nil)
        #expect(line(.absent, photo: true).issue == .badRecord)
        #expect(line(.absent, detail: "Mark").issue == .badRecord)
        #expect(line(.clear, detail: "Mark").issue == .badRecord)
        #expect(line(.blocked, concerns: [.leak]).issue == .badRecord)
        #expect(line(.concern).issue == .pickConcern)
        #expect(line(.concern, concerns: [.mark, .other]).issue == .describe)
        #expect(line(.concern, concerns: [.mark, .mark]).issue == .badRecord)
        #expect(line(.concern, concerns: [.unrecognized("claim")]).issue == .badRecord)
        #expect(walk([line()], day: .init(year: 2200, month: 1, day: 1)).issue == .badDate)
        #expect(walk([line()], day: .init(year: 2001, month: 2, day: 29)).issue == .badDate)
        #expect(walk([line()], day: .init(year: 2000, month: 2, day: 29)).issue == nil)
        #expect(walk([line()], number: 41).issue == .badRecord)
        #expect(walk([line(), line(.blocked)]).issue == .badRecord)
        #expect(walk([line()], region: .unrecognized("Seattle")).issue == .badRecord)
        let all = walk(
            RentalAreaPart.allKnown.map {
                line(.concern, part: $0, concerns: RentalConcern.allKnown, detail: "Near the window", photo: true)
            }, number: 40)
        #expect(all.issue == nil && all.summary.concerns == 11 && all.summary.open.isEmpty)
    }

    private func replacing(_ source: Any, at path: ArraySlice<Substring>, with value: Any?) throws -> Any {
        if path.isEmpty { return try #require(value) }
        let first = try #require(path.first)
        if let index = Int(first), var arr = source as? [Any] {
            arr[index] = try replacing(arr[index], at: path.dropFirst(), with: value)
            return arr
        }
        let key = String(first)
        var obj = try #require(source as? [String: Any])
        if path.count == 1 {
            obj[key] = value
        } else {
            let nested = try #require(obj[key])
            obj[key] = try replacing(nested, at: path.dropFirst(), with: value)
        }
        return obj
    }

    @Test func rejectTheSameDamagedRecordsAsTheGuide() throws {
        let cases = try #require(
            try JSONSerialization.jsonObject(with: VectorFixtures.load("schemas/vectors/rental-rejections.json"))
                as? [[Any]])
        #expect(cases.count >= 56)
        let raw = try bytes()
        let original = try JSONSerialization.jsonObject(with: raw)
        for row in cases {
            let path = try #require(row.first as? String)
            let changed = try replacing(
                original, at: path.split(separator: ".")[...], with: row.count == 2 ? row[1] : nil)
            let modified = try JSONSerialization.data(withJSONObject: changed)
            #expect(throws: SeattleFileError.self, "Invalid field \(path)") { try SeattleFile(data: modified) }
        }
        let duplicate = String(decoding: raw, as: UTF8.self).replacingOccurrences(
            of: "\"home\":", with: "\"\\u0068ome\":\"entering\",\"home\":")
        #expect(throws: SeattleFileError.format) { try SeattleFile(data: Data(duplicate.utf8)) }
    }

    @Test func familiesCanStillOpenAllTheirEarlierFiles() throws {
        for (i, path) in [
            "fixtures/SeattleBook/example", "vectors/seattle-portable", "vectors/seattle-planner",
            "vectors/seattle-choices", "vectors/seattle-release", "vectors/seattle-shifts",
            "fixtures/SeattleServiceFile/seattle",
        ].enumerated() {
            let raw = try VectorFixtures.load("schemas/\(path).json")
            let earlier = try SeattleFile(data: raw)
            #expect(earlier.version == String(i + 1) && earlier.walks.isEmpty)
        }
        let obj = try #require(try JSONSerialization.jsonObject(with: bytes()) as? [String: Any])
        var minimal = obj
        var move = try #require(obj["move"] as? [String: Any])
        move["bookings"] = []
        move["done"] = []
        minimal["move"] = move
        var always = try #require(obj["walks"] as? [[String: Any]])
        let sample = always[0]
        func opened() throws -> SeattleFile {
            minimal["walks"] = always
            return try SeattleFile(data: JSONSerialization.data(withJSONObject: minimal))
        }
        #expect(try opened().version == "8")
        while always.count < 100 {
            var copy = sample
            copy["id"] = UUID().uuidString.lowercased()
            always.append(copy)
        }
        #expect(try opened().walks.count == 100)
        var extra = sample
        extra["id"] = UUID().uuidString.lowercased()
        always.append(extra)
        #expect(throws: SeattleFileError.self) { try opened() }
    }
}
