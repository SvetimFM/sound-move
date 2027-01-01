import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct SeattleUtilityStorageTests {
    private let clock = HLCGenerator()
    private let device = UUID()
    private func context() -> CommandContext { CommandContext(deviceId: device, hlcGenerator: clock) }
    private func bytes(_ path: String = "fixtures/SeattleServiceFile/seattle") throws -> Data {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        return try Data(contentsOf: root.appendingPathComponent("schemas/\(path).json"))
    }

    @Test func fridaySundayAndWednesday() throws {
        let raw = try SeattleFile(data: bytes())
        let file = try SeattleCopyReader(data: bytes("vectors/seattle-services-locked")).unlock(
            "Practice only 🌲 · Mudanza del café")
        #expect(raw.book == file.book && file.version == "7")
        let notes = SeattlePreview(file).records.flatMap(\.lines).map { $0.title + " " + $0.detail }.joined(
            separator: " ")
        for word in ["Old home", "New home", "Earlier", "2027-01-08", "2027-01-12", "2027-01-13", "Confirm directly"] {
            #expect(notes.contains(word))
        }
        let store = try HouseholdStore()
        let creation = try Commands.createHousehold(context: context())
        try store.append(creation)
        let family = creation[0].streamId
        let batch = try file.prepare(in: family, context: context())
        try store.saveSeattleImport(batch)
        func board() throws -> MoveBoard { try #require(try store.moveBoard(id: batch.moveID)) }
        let start = try board()
        func save(_ action: MoveAction, move: UUID? = nil, household: UUID? = nil) throws {
            try store.saveMoveAction(
                action, moveID: move ?? batch.moveID, householdID: household ?? family, context: context(),
                custody: context())
        }
        let left = UtilityStop(start, home: .old)
        let right = UtilityStop(start, home: .new)
        #expect(left.date?.description == "2027-01-13" && right.date?.description == "2027-01-08")
        #expect(left.truck?.description == "2027-01-10" && right.truck == left.truck)
        #expect(!start.done.contains(left.completion))
        #expect(start.done.contains(right.completion))
        #expect(start.conflicts.isEmpty)
        #expect(start.bookings.filter { $0.value.kind.utilityHome != nil }.count == 2)
        #expect(start.bookings.allSatisfy { row in !file.book.bookings.contains { $0.id == row.id } })
        let date = try #require(left.date)
        try save(.task(left.completion, done: true))
        let another = try file.prepare(in: family, context: context())
        try store.saveSeattleImport(another)
        #expect(throws: MoveInputError.reference) { try save(.utilityDay(left, date.shifted(4)), move: another.moveID) }
        #expect(throws: MoveInputError.reference) { try save(.utilityDay(left, date.shifted(4)), household: UUID()) }
        try save(.utilityDay(left, date.shifted(4)))
        #expect(throws: MoveInputError.reference) { try save(.utilityDay(left, date.shifted(4))) }
        #expect(throws: MoveInputError.reference) { try save(.task(left.completion, done: true)) }
        let after = try board()
        let now = UtilityStop(after, home: .old)
        #expect(now.date == date.shifted(4) && !after.done.contains(now.completion))
        #expect(after.done.contains(right.completion))
        #expect(after.activity.contains { $0.id == left.bookingID })
        #expect(after.entries.count == start.entries.count + 2)
        let origin = try #require(after.origin)
        let oldAddress = origin.address
        let home = Address(
            line1: "12 Sample Way", line2: nil, city: oldAddress.city, region: "WA", postalCode: "98101", country: "US",
            latitude: nil, longitude: nil)
        try save(.task(now.completion, done: true))
        for address in [home, oldAddress] {
            try store.append([Commands.setAddress(for: origin, address: address, context: context())])
        }
        let returned = try board()
        #expect(!returned.done.contains(UtilityStop(returned, home: .old).completion))
        #expect(returned.done.contains(UtilityStop(returned, home: .new).completion))
        #expect(throws: MoveInputError.reference) { try save(.utilityDay(now, date)) }
    }

    @Test func onlyTheActiveDayCanBeCheckedAndARemovedCorrectionCannotReapplyIt() throws {
        let obj = try #require(try JSONSerialization.jsonObject(with: bytes()) as? [String: Any])
        let move = try #require(obj["move"] as? [String: Any])
        let rows = try #require(move["bookings"] as? [[String: Any]])
        func checked(_ index: Int) throws -> SeattleFile {
            let id = try #require(rows[index]["id"] as? String)
            var plan = move
            var wrapper = obj
            plan["done"] = ["services-old", "services-new", "booking-" + id]
            wrapper["move"] = plan
            return try SeattleFile(data: JSONSerialization.data(withJSONObject: wrapper))
        }
        #expect(throws: SeattleFileError.reference) { try checked(0) }
        let file = try checked(2)
        let store = try HouseholdStore()
        let creation = try Commands.createHousehold(context: context())
        let family = creation[0].streamId
        try store.append(creation)
        let batch = try file.prepare(in: family, context: context())
        try store.saveSeattleImport(batch)
        func board() throws -> MoveBoard { try #require(try store.moveBoard(id: batch.moveID)) }
        func save(_ action: MoveAction) throws {
            try store.saveMoveAction(
                action, moveID: batch.moveID, householdID: family, context: context(), custody: context())
        }
        let first = try board()
        let current = UtilityStop(first, home: .old)
        let original = try #require(current.date)
        #expect(first.done.contains(current.dayCompletion) && first.done.contains(current.completion))
        try save(.utilityDay(current, original.shifted(1)))
        let changed = UtilityStop(try board(), home: .old)
        try save(.delete(#require(changed.bookingID)))
        let restored = try board()
        let again = UtilityStop(restored, home: .old)
        #expect(again.date == original && again.bookingID == current.bookingID)
        #expect(again.completion != current.completion)
        #expect(!restored.done.contains(again.completion) && !restored.done.contains(again.dayCompletion))
        #expect(throws: MoveInputError.reference) { try save(.task(changed.dayCompletion, done: true)) }
        #expect(!restored.entries.contains { $0.streamId == changed.bookingID })
        #expect(restored.done.contains(UtilityStop(restored, home: .new).completion))
    }

    @Test func unknownSideOrOlderFormatNeverAcceptsAnInventedDate() throws {
        let obj = try #require(try JSONSerialization.jsonObject(with: bytes()) as? [String: Any])
        let move = try #require(obj["move"] as? [String: Any])
        let bookings = try #require(move["bookings"] as? [[String: Any]])
        func rejected(_ edit: (inout [[String: Any]]) -> Void) throws {
            var bad = bookings
            edit(&bad)
            var copy = obj
            var m = move
            m["bookings"] = bad
            copy["move"] = m
            let data = try JSONSerialization.data(withJSONObject: copy)
            #expect(throws: SeattleFileError.self) { try SeattleFile(data: data) }
        }
        try rejected { $0[2]["supersedesId"] = NSNull() }
        try rejected { $0[1]["kind"] = "services_third" }
        try rejected { $0[1]["label"] = "Untrusted callback" }
        try rejected { $0[1]["endOn"] = "2027-01-11" }
        try rejected { $0[1]["provider"] = "Someone" }
        try rejected { $0[1]["supersedesId"] = $0[0]["id"] }
        try rejected {
            $0[2]["startOn"] = "2027-02-29"
            $0[2]["endOn"] = "2027-02-29"
        }
        #expect(throws: SeattleFileError.format) { try SeattleFile(data: JSONSerialization.data(withJSONObject: move)) }
        var empty = move
        empty["bookings"] = []
        empty["done"] = []
        var wrapper = obj
        wrapper["move"] = empty
        #expect(throws: SeattleFileError.format) {
            try SeattleFile(data: JSONSerialization.data(withJSONObject: wrapper))
        }
    }
}
