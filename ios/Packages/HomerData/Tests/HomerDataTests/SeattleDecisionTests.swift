import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// Exactly the bytes exercised by kit/test/methods.test.mjs. This move has a
/// selected offer, disputed extra, split delivery and two checked plan tasks.
@Suite struct SeattleDecisionTests {
    private let device = UUID()
    private let clock = HLCGenerator()
    private func command() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
    private let day = CalendarDate(year: 2028, month: 1, day: 1)
    private func bytes() throws -> Data {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        return try Data(contentsOf: root.appendingPathComponent("schemas/vectors/seattle-choices.json"))
    }

    @Test func filePreservesTheAnswersAndOnlyTheReviewedCompletions() throws {
        let file = try SeattleFile(data: bytes())
        #expect(file.version == "4")
        let a = try #require(file.choices?.answers)
        #expect(a.budgetText == "2796.49" && a.canDrive == false && a.vehicle == nil)
        #expect(a.hiredLoading == true && a.firmDays == true && a.placement == true)
        #expect(a.priority == .convenience && a.packing == .shared)
        let db = try HouseholdStore()
        let initial = try Commands.createHousehold(context: command())
        try db.append(initial)
        let household = initial[0].streamId
        var ids = Set<UUID>()
        var sites = Set<String>()
        for index in 0..<3 {
            let batch = try file.prepare(in: household, context: command(), packing: index == 2 ? .mover : nil)
            #expect(
                batch.events.allSatisfy { e in
                    e.provenance.contains { $0.extractor.task == "seattle_import" && $0.extractor.taskVersion == "4" }
                })
            try db.saveSeattleImport(batch)
            let board = try #require(try db.moveBoard(id: batch.moveID))
            let keys = Set(board.entries.map(\.streamId) + board.items.map(\.id) + [batch.moveID])
            #expect(ids.isDisjoint(with: keys))
            ids.formUnion(keys)
            let fingerprint = try #require(board.plan?.preferences?.sites)
            #expect(!sites.contains(fingerprint))
            sites.insert(fingerprint)
            #expect(!board.needsPlacementReview)
            #expect(board.plan?.method == .professional && board.selected != nil)
            #expect(!board.openIncidents.isEmpty)
            var expected = a
            if index == 2 { expected.packing = .mover }
            #expect(board.methodAnswers == expected)
            let schedule = board.schedule(today: day)
            for key in ["plan-pack-", "plan-load-"] {
                let task = try #require(schedule.first { $0.id.hasPrefix(key) })
                #expect(task.done == (index != 2))
                #expect(task.id.hasSuffix(String(fingerprint.prefix(12))))
            }
            let reviews = board.costReviews(now: Date())
            #expect(reviews.count == 2 && reviews.allSatisfy { $0.comparable == nil })
            // A 32-hex UID can contain "2796" by chance. Verify the opaque
            // form, then require byte-for-byte equality for every property
            // (including every UID) when only the spending limit disappears.
            let stamp = Date(timeIntervalSince1970: 1_835_680_000)
            var edit = MethodChoice(board, now: Date())
            edit.answers.budgetText = ""
            try db.saveMoveAction(.chooseMethod(edit), moveID: batch.moveID, householdID: household,
                                  context: command(), custody: command())
            let withoutBudget = try #require(try db.moveBoard(id: batch.moveID))
            #expect(withoutBudget.methodAnswers.budgetText == "")
            for detailed in [true, false] {
                let snapshot = MoveCalendar(board: board, today: day, includeLabels: detailed)
                let control = MoveCalendar(board: withoutBudget, today: day, includeLabels: detailed)
                let data = snapshot.export(now: stamp)
                #expect(!snapshot.events.isEmpty)
                #expect(data == control.export(now: stamp))
                let lines = String(decoding: data, as: UTF8.self).components(separatedBy: "\r\n")
                let ids = lines.filter { $0.hasPrefix("UID:") }
                #expect(ids.count == snapshot.events.count)
                for id in ids {
                    #expect(id.range(of: #"^UID:[0-9a-f]{32}@homer\.invalid$"#, options: .regularExpression) != nil)
                }
                let text = lines.filter { !$0.hasPrefix("UID:") }.joined()
                #expect(!text.contains("2796") && !text.contains("2,796") && !text.contains("279649"))
                #expect(!text.localizedCaseInsensitiveContains("budget"))
            }
            if index == 0 {
                let home = try #require(board.destination)
                let next = Address(
                    line1: "2 Example Court", line2: nil, city: home.address.city,
                    region: "WA", postalCode: "98402", country: "US", latitude: nil, longitude: nil)
                try db.append([Commands.setAddress(for: home, address: next, context: command())])
                let changed = try #require(try db.moveBoard(id: batch.moveID))
                #expect(changed.needsPlacementReview && changed.methodAnswers.placement == nil)
                #expect(changed.schedule(today: day).contains { $0.id.hasPrefix("plan-pack-") && !$0.done })
            }
        }
        #expect(try db.moves().count == 3)
    }

    @Test func aDeliberateZeroIsNotAnOmittedBudget() throws {
        let original = String(decoding: try bytes(), as: UTF8.self)
        let replaced = original.replacingOccurrences(of: "279649", with: "0")
        let file = try SeattleFile(data: Data(replaced.utf8))
        #expect(file.choices?.budget?.amountCents == 0)
        #expect(file.choices?.answers.budgetText == "0.00")
    }

    @Test func changedEnvelopeLimitsAndTasksAreRejectedBeforeWriting() throws {
        let start = String(decoding: try bytes(), as: UTF8.self)
        for (from, to) in [
            (#""homer.seattle/4""#, #""homer.seattle/3""#),
            (#""canDrive": false"#, #""canDrive": null, "paid": true"#),
            (#""canDrive": false"#, #""canDrive": 1"#),
            (#""firmDays": true"#, #""firmDays": "yes""#),
            (#""hiredLoading": true"#, #""hiredLoading": null"#),
            (#""placement": true,"#, ""),
            (#""vehicle": null"#, #""vehicle": []"#),
            (#""priority": "convenience""#, #""priority": "everything""#),
            (#""plan-load""#, #""plan-driver""#),
            ("279649", "-1"), ("279649", "1000000000"), ("279649", "0.01"),
        ] {
            #expect(start.contains(from))
            let invalid = start.replacingOccurrences(of: from, with: to)
            #expect(throws: SeattleFileError.self) { try SeattleFile(data: Data(invalid.utf8)) }
        }
        let selected = #""selected": "a045af15-e80d-41f0-ab85-000000000010""#
        #expect(start.contains(selected))
        let noDriver = start.replacingOccurrences(of: selected, with: #""selected": null"#).replacingOccurrences(
            of: #""method": "professional""#, with: #""method": "rental""#)
        #expect(throws: SeattleFileError.value) { try SeattleFile(data: Data(noDriver.utf8)) }
    }
}
