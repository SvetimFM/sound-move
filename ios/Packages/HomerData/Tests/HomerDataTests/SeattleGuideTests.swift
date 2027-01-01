import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

@Suite struct SeattleGuideTests {
    private let generator = HLCGenerator()
    private let device = UUID()
    private func command() -> CommandContext { .init(deviceId: device, hlcGenerator: generator) }

    private func bytes(_ name: String = "SeattleGuide") throws -> Data {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        return try Data(contentsOf: root.appendingPathComponent(
            "HomerContracts/Tests/HomerContractsTests/Fixtures/\(name)/example.json"))
    }

    private func changed(_ edits: [(String, String)]) throws -> Data {
        var raw = String(decoding: try bytes(), as: UTF8.self)
        for (old,new) in edits {
            try #require(raw.contains(old))
            raw = raw.replacingOccurrences(of: old, with: new)
        }
        return Data(raw.utf8)
    }

    @Test func ambiguousOrInconsistentGuideIsNeverAnImport() throws {
        for (old, new) in [
            (#""format": "homer.seattle/2""#, #""format":"homer.seattle/1","format":"homer.seattle/2""#),
            (#""plannedBoxes": 34"#, #""plann\u0065dBoxes": 1, "plannedBoxes":34"#),
            (#""careOn": "2027-03-28""#, #""careOn":"2027-03-28","careOn":null"#),
            (#""format": "homer.seattle/1""#, #""format":"homer.seattle/2""#),
            (#""phone": "same""#, #""phone":"206-555-0100""#),
            (#""callback": "confirmed""#, #""callback":"confirmed","verified":true"#),
            (#""volumeCuFt": 1240"#, #""volumeCuFt":null"#),
            (#""volumeCuFt": 1240"#, #""volumeCuFt":1240.234"#),
            (#""volumeCuFt": 1240"#, #""volumeCuFt":0"#),
            (#""highCuFt": 18"#, #""highCuFt":11"#),
            (#""highLb": 125"#, #""highLb":null"#),
            (#""highLb": 125"#, #""highLb":5001"#),
            (#""longestIn": 72"#, #""longestIn":72.001"#),
            (#""quotedBoxes": 18"#, #""quotedBoxes":18.5"#),
            (#""plannedBoxes": 34"#, #""plannedBoxes":null"#),
            (#""treatment": "extra""#, #""treatment":"included""#),
            (#""amountCents": 15000"#, #""amountCents":5000"#),
            (#""amountCents": 61000"#, #""amountCents":-1"#),
            (#""vendor": "Sample help""#, #""vendor":"Gate code 1234""#),
            (#""fromCity": "Seattle""#, #""fromCity":"Example Avenue""#),
            (#""workers": 2"#, #""workers":0"#),
            (#""hours": 3"#, #""hours":3.001"#),
            (#""careOn": "2027-03-28""#, #""careOn":"2027-02-29""#),
            (#""previousOn": "2027-01-07""#, #""previousOn":"2027-01-08""#),
            (#""room": "Dining nook""#, #""room":"Entry pin 2388""#),
            (#""room": "Dining nook""#, #""room":"\u202eDining nook""#),
            (#""status": "damaged""#, #""status":"loaded""#)
        ] {
            let input = try changed([(old,new)])
            #expect(throws: SeattleFileError.self) { try SeattleFile(data: input) }
        }
        let deep = Data((String(repeating: "[", count: 300) + "0" + String(repeating: "]", count: 300)).utf8)
        #expect(throws: SeattleFileError.format) { try SeattleFile(data: deep) }
        let original = try bytes("SeattleBook")
        let duplicate = Data((#"{"checks":[],"# + String(decoding: original, as: UTF8.self).dropFirst()).utf8)
        #expect(throws: SeattleFileError.format) { try SeattleFile(data: duplicate) }
    }

    @Test func crossReferencesMustStayInTheirOwnFileAndClassOfRecords() throws {
        func id(_ index: Int) -> String { "a0300000-5254-427a-8230-" + String(format: "%012d", index) }
        for (name, before, after) in [
            ("id",27,1), ("itemId",8,7), ("itemId",8,11), ("offerId",2,7),
            ("entryId",2,11), ("entryId",12,11), ("entryId",15,12),
            ("checkId",3,2), ("checkId",3,4), ("checkId",3,99),
            ("supersedesId",23,24), ("supersedesId",23,6)
        ] {
            let input = try changed([("\"\(name)\": \"\(id(before))\"", "\"\(name)\": \"\(id(after))\"")])
            #expect(throws: SeattleFileError.self) { try SeattleFile(data: input) }
        }
    }

    @Test func reviewExplainsNineWorksheetsWithIndependentLinksAndProvenance() throws {
        let file = try SeattleFile(data: bytes())
        let preview = SeattlePreview(file)
        #expect(preview.hasCalls)
        #expect(preview.agreements.count == 2)
        #expect(preview.selected == preview.agreements[1].title)
        let bid = preview.agreements[1].lines
        #expect(bid.contains { $0.detail.contains("Office disputed offer or payee") && $0.detail.contains("Phone numbers differ") })
        #expect(bid.contains { $0.title.contains("18 quoted") && $0.detail.contains("34 planned") })
        #expect(bid.contains { $0.title.contains("Oak table") && $0.detail.contains("0 in this bid") })
        #expect(bid.contains { $0.detail.contains("$80.00–$150.00") })
        #expect(bid.contains { $0.title == "Pickup" && $0.detail == "2027-01-08" })
        let table = try #require(preview.belongings.first { $0.title.contains("Oak table") })
        #expect(table.detail.contains("12–18 ft³ · from file"))
        #expect(table.detail.contains("90–125 lb · from file"))
        #expect(table.detail.contains("Longest side 72 in"))
        #expect(!table.detail.contains("rough"))
        #expect(preview.belongings.last?.detail.contains("30% confidence") == true)
        let history = preview.records.flatMap(\.lines)
        #expect(history.contains { $0.detail.contains("2 flights") })
        #expect(history.contains { $0.title.hasPrefix("Earlier") && $0.detail.contains("$350.00") })
        #expect(history.contains { $0.title.hasPrefix("Current") && $0.detail.contains("$400.00") })
        #expect(history.contains { $0.title == "Earlier pickup" && $0.detail.contains("2027-01-07") })
        #expect(history.contains { $0.title.contains("$2,400.00") && $0.detail.contains("1,700 ft³") })
        #expect(history.contains { $0.title.contains("Oak table") && $0.detail.contains("Repair $385.00") && !$0.detail.contains("$321.00") })
        #expect(history.contains { $0.title.contains("Oak table") && $0.detail.contains("Requested $321.00") })
        #expect(history.contains { $0.title.contains("Oak table") && $0.detail.contains("Dining nook · Care 2027-03-28") })
        #expect(!history.contains { $0.detail.lowercased().contains("a0300000-") })
        let legacy = SeattlePreview(try SeattleFile(data: bytes("SeattleBook")))
        #expect(!legacy.hasCalls)
        #expect(legacy.belongings[1].detail.contains("rough estimate"))
        #expect(!legacy.belongings[1].detail.contains("from file"))
    }

    @Test func anUncheckedCorrectionRemovesTheActiveRoomFromThePreview() throws {
        let extra = #"""
        {"id":"a0300000-5254-427a-8230-000000000029","occurredAt":"2026-12-27T11:22:00.002Z",
        "subjectId":"a0300000-5254-427a-8230-000000000008","status":"unchecked","detail":null,"offerId":null}
        """#
        var doc = try #require(JSONSerialization.jsonObject(with: bytes()) as? [String: Any])
        var move = try #require(doc["move"] as? [String: Any])
        var reports = try #require(move["conditions"] as? [Any])
        reports.append(try JSONSerialization.jsonObject(with: Data(extra.utf8)))
        move["conditions"] = reports
        doc["move"] = move
        let preview = SeattlePreview(try SeattleFile(data: JSONSerialization.data(withJSONObject: doc)))
        #expect(preview.records.last?.lines.last?.detail.hasPrefix("History · confirm receipt") == true)
    }

    @Test func allNineWorksheetsReachTheRightRecordsAfterRekeyRetryAndReversedArrival() throws {
        let legacy = try SeattleFile(data: bytes("SeattleBook"))
        let file = try SeattleFile(data: bytes())
        let forms = try #require(file.worksheets)
        #expect(legacy.book == file.book)
        #expect(legacy.worksheets == nil)
        let household = try Commands.createHousehold(context: command())
        let context = command()
        let batch = try file.prepare(in: household[0].streamId, context: context)
        let retry = try file.prepare(in: household[0].streamId, context: context)
        #expect(batch.events.map(\.id) == retry.events.map(\.id))
        #expect(batch.events.map(\.event) == retry.events.map(\.event))
        let json = String(decoding: try HomerJSON.encoder.encode(batch.events), as: UTF8.self)
        #expect(!json.lowercased().contains("a0300000-5254-427a-8230-"))
        #expect(batch.events.allSatisfy { $0.recordedAt == nil && $0.provenance.contains {
            $0.extractor.task == "seattle_import" && $0.extractor.taskVersion == "2"
        } })
        let store = try HouseholdStore()
        #expect(throws: SeattleFileError.account) { try store.saveSeattleImport(batch) }
        #expect(try store.homes().isEmpty)
        try store.append(household)
        try store.saveSeattleImport(batch)
        try store.saveSeattleImport(retry)
        let second = try HouseholdStore()
        try second.append(household)
        try second.append(Array(batch.events.reversed()))
        try second.append(batch.events)
        for db in [store,second] {
            let b = try #require(try db.moveBoard(id: batch.moveID))
            let o = try #require(b.selected)
            let table = try #require(b.moving.first)
            #expect(try db.moves().count == 1)
            #expect(try db.homes().count == 2)
            #expect(b.checks[o.id]?.value.inquiry == forms.calls[0].inquiry)
            #expect(b.carrierChecks[o.id]?.value.inquiry == forms.calls[1].inquiry)
            let handoff = HandoffCheck(board: b, offer: o, now: forms.measurements[0].occurredAt)
            #expect(handoff.concerns.count == 3)
            #expect(handoff.gaps.contains { $0.contains("imported") })
            #expect(table.volumeRange.lowCuFt == 12 && table.volumeRange.highCuFt == 18)
            #expect(table.weightRange.highLb == 125)
            #expect(table.volumeRange.method == "household_review" && table.volumeRange.confidence == nil)
            #expect(table.dimensionRange?.highIn == 72)
            #expect(b.requirements?.value.origin.stairs == 2)
            #expect(b.requirements?.value.destination.elevator == true)
            let scope = ScopeReview(b, offer: o)
            #expect(scope.differences.first?.piece.id == table.id)
            #expect(scope.differences.first?.quoted == 0)
            #expect(scope.quotedBoxes == 18 && scope.plannedBoxes == 34)
            #expect(scope.lowerCents == 178015 && scope.upperCents == 185015)
            #expect(scope.openServices.count == 3)
            #expect(b.reservations.count == 1)
            let rental = try #require(b.reservations.first)
            #expect(rental.value.terms.total?.amountCents == 40000)
            #expect(b.earlierReservations(rental).first?.value.terms.total?.amountCents == 35000)
            #expect(b.competingDates.isEmpty)
            #expect(b.pickup?.earliestOn == file.book.profile.pickupOn)
            let pickup = try #require(b.bookings.first { $0.value.kind == .pickup })
            let previous = try #require(pickup.value.supersedesId)
            let original = try #require(b.entries.first { $0.streamId == previous })
            guard case .moveBookingRecorded(let earlier) = original.event else { Issue.record("Earlier booking missing"); return }
            #expect(earlier.startOn == forms.earlierDates[0].previousOn)
            let invoice = try #require(b.charges.first { $0.value.kind == .extraRequested })
            let comparison = try db.compareShipment(moveID: b.move.id, chargeID: invoice.id)
            #expect(comparison.change == "+460 ft³")
            #expect(comparison.before == nil && comparison.after == nil && comparison.unavailable != nil)
            #expect(b.measurements.count == 2)
            let damage = try #require(b.observations.first { $0.value.status == .damaged })
            #expect(b.lossValues[damage.id]?.value.declaredValue?.amountCents == 61000)
            #expect(b.lossValues[damage.id]?.value.repairEstimate?.amountCents == 38500)
            #expect(b.issues[damage.id]?.value.amount?.amountCents == 32100)
            #expect(b.homeRecords[table.id]?.value.careOn == forms.placements[0].careOn)
            #expect(b.settledRooms.first?.name == "Dining nook")
            #expect(b.settledRooms.first?.items.first?.id == table.id)
            let home = HomeScreenIndex(b, today: .civil(Date()))
            let unpack = home.unpacking
            #expect(unpack.find().showAll && unpack.find(filter: .reports).rows.count == 2)
            let carton = try #require(unpack.find("Caja #001", filter: .reports).rows.first)
            #expect(carton.carton && carton.missing == 1 && carton.labelNote == "Mugs")
            #expect(carton.subjectID == b.boxes.first?.id && carton.contents == nil)
            #expect(home.directory.matching("Box 01").isEmpty)
            for query in ["Item 02", "table dining room", "nook oak"] {
                let row = try #require(unpack.find(query, filter: .all).rows.first)
                #expect(row.subjectID == table.id && row.links.isEmpty && row.damaged == 1 && row.received)
                #expect(home.directory.matching(query).flatMap(\.items).map(\.id) == [table.id])
            }
            #expect(unpack.find("Stool", filter: .all).rows.isEmpty)
            #expect(unpack.find("kitchen mugs", filter: .all).rows == [carton])
            #expect(b.documents.isEmpty && b.captures.isEmpty)
        }
    }

    /// The browser test recreates this exact vector by submitting the guide's
    /// ordinary forms, with only local clock readings and UUIDs normalized.
    @Test func realFormExportWithLeapDayUnicodeAndExactCents() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        let bytes = try Data(contentsOf: root.appendingPathComponent("schemas/vectors/seattle-portable.json"))
        let file = try SeattleFile(data: bytes)
        #expect(file.route == .interstate)
        #expect(file.paidCents == 22855 && file.requestedCents == 23599)
        let preview = SeattlePreview(file)
        #expect(preview.belongings.first?.detail.contains("12.34–15.25 ft³ · from file") == true)
        let initial = try Commands.createHousehold(context: command())
        let store = try HouseholdStore()
        try store.append(initial)
        let move = try file.prepare(in: initial[0].streamId, context: command())
        try store.saveSeattleImport(move)
        let b = try #require(try store.moveBoard(id: move.moveID))
        let offer = try #require(b.selected)
        #expect(b.delivery?.earliestOn.description == "2028-02-29")
        #expect(b.reservations.first?.value.terms.hours == 2.5)
        #expect(b.checks[offer.id]?.value.inquiry?.callback == .denied)
        #expect(b.checks[offer.id]?.value.inquiry?.phone == .different)
        #expect(b.settledRooms.first?.name == "Café corner")
        #expect(b.settledRooms.first?.items.first?.label.contains("Sillón azul") == true)
        let damage = try #require(b.observations.first { $0.value.status == .damaged })
        #expect(b.lossValues[damage.id]?.value.declaredValue?.amountCents == 0)
        #expect(b.lossValues[damage.id]?.value.repairEstimate?.amountCents == 22413)
        #expect(b.issues[damage.id]?.value.amount?.amountCents == 20001)
        let scope = ScopeReview(b, offer: offer)
        #expect(scope.plannedBoxes == 1 && scope.quotedBoxes == 0)
        #expect(scope.lowerCents == 193376 && scope.upperCents == 195102)
        let extra = try #require(b.charges.first { $0.value.kind == .extraRequested })
        let comparison = try store.compareShipment(moveID: b.move.id, chargeID: extra.id)
        #expect(comparison.change == "+9.55 ft³")
    }

    @Test func aPartialSizeUsesTheReportedAxisAndDoesNotTurnALooseBoxNameIntoACarton() throws {
        let file = try SeattleFile(data: changed([
            (#""lowCuFt": 12,"#, #""lowCuFt": null,"#), (#""highCuFt": 18"#, #""highCuFt": null"#),
            ("Oak table", "Tool box"), ("00:20:00.000Z", "00:20:00.842Z")
        ]))
        let initial = try Commands.createHousehold(context: command())
        let store = try HouseholdStore()
        try store.append(initial)
        let move = try file.prepare(in: initial[0].streamId, context: command())
        try store.saveSeattleImport(move)
        let b = try #require(try store.moveBoard(id: move.moveID))
        let item = try #require(b.moving.first)
        let line = try #require(SeattlePreview(file).belongings.first { $0.title.contains("Tool box") })
        #expect(line.detail.contains("ft³ · rough estimate") && line.detail.contains("lb · from file"))
        #expect(item.volumeRange.method == "packed_size_v1")
        #expect(item.weightRange.method == "household_review")
        #expect(item.weightRange.highLb == 125)
        #expect(ScopeInventory(b).loose.map(\.id) == [item.id])
        #expect(ScopeInventory(b).numbered == 1 && ScopeInventory(b).listed == 0)
    }
}
