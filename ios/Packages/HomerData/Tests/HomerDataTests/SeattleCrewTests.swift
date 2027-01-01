import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

@Suite struct SeattleCrewTests {
    private let device = UUID()
    private let clock = HLCGenerator()
    private func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
    private func bytes(_ path: String = "vectors/seattle-shifts") throws -> Data {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        return try Data(contentsOf: root.appendingPathComponent("schemas/\(path).json"))
    }

    @Test func allEarlierSectionsPrivateTimesAndResumption() throws {
        let raw = try SeattleFile(data: bytes())
        let file = try SeattleCopyReader(data: bytes("vectors/seattle-shifts-locked")).unlock(
            "Practice only 🌲 · Mudanza del café")
        #expect(file.version == "6" && file.shifts == raw.shifts && raw.shifts.count == 2)
        #expect(file.deliveryReports == raw.deliveryReports && file.book == raw.book)
        #expect(file.planning == raw.planning && file.choices == raw.choices && file.worksheets == raw.worksheets)
        #expect(file.deliveryReports != nil && file.planning != nil && file.choices != nil)
        let preview = SeattlePreview(file)
        let paper = try #require(preview.records.first { $0.title == "Crew log 1" })
        let text = paper.lines.map(\.detail).joined(separator: "\n")
        for v in ["12:30", "Corrected", "Entered later", "12:28", "153 min", "630.00", "180.00", "45.00", "90.00"] {
            #expect(text.contains(v), "\(v)")
        }
        #expect(preview.records.contains { $0.title == "Crew log 2" })
        let db = try HouseholdStore()
        let creation = try Commands.createHousehold(context: context())
        let household = creation[0].streamId
        try db.append(creation)
        var ids = Set(file.shifts.map(\.id))
        for _ in 0..<2 {
            let batch = try file.prepare(in: household, context: context())
            try db.saveSeattleImport(batch)
            let board = try #require(try db.moveBoard(id: batch.moveID))
            #expect(board.crewLogs.count == 2 && board.crewLogs.filter(\.open).count == 1)
            let finished = try #require(board.crewLogs.first { !$0.open })
            let open = try #require(board.crewLogs.first { $0.open })
            for key in [finished.id, open.id] {
                let inserted = ids.insert(key).inserted
                #expect(inserted)
                #expect(board.entries.first { $0.streamId == key }?.custodyLink == nil)
            }
            let row = try #require(finished.current)
            let s = row.value.shift
            #expect(row.fromGuide && row.value.previousIds.isEmpty && row.value.seriesId == nil)
            #expect(s.offerId != nil && s.offerId == board.selected?.id)
            #expect(s.offerId != file.shifts[0].shift.offerId)
            #expect(s.marks == file.shifts[0].shift.marks && s.retired == file.shifts[0].shift.retired)
            #expect(s.bill == file.shifts[0].shift.bill)
            #expect(try CrewReview(s).priceDifference?.delta == 4500...9000)
            let end = try CrewMoment(local: "2028-02-29 14:30", zone: "seattle").mark(
                .end, source: .entered, now: Date(timeIntervalSince1970: 1_900_000_000))
            try db.saveMoveAction(
                .crew(.edit(open, .mark(end))), moveID: batch.moveID, householdID: household, context: context(),
                custody: context())
            let after = try #require(try db.moveBoard(id: batch.moveID))
            let next = try #require(after.crewLogs.first(where: { $0.id == open.id })?.current)
            #expect(!next.fromGuide && next.value.previousIds == [open.id])
            #expect(after.crewLogs.first { $0.id == open.id }?.includesGuide == true)
            #expect(try CrewReview(next.value.shift).observed.work == 75)
            #expect(after.charges == board.charges && after.releases == board.releases)
            #expect(MoveBalance(after) == MoveBalance(board))
            #expect(after.pendingRelease?.id == board.pendingRelease?.id && board.pendingRelease != nil)
            #expect(after.costOptions.count == 2)
            let issue = try #require(after.pendingRelease)
            let claim = try ClaimReview(board: after, incidentID: issue.id).selected(ClaimSelection())
            for v in ["Crew log", "12:28", "630.00", "12:30", "153 min"] {
                #expect(!claim.text.contains(v), "\(v)")
            }
        }
        #expect(try db.moves().count == 2)
    }

    @Test func untrustedLogIdsWallTimesPriorReadingsAndHiddenTerms() throws {
        let data = try bytes("fixtures/SeattleShiftFile/seattle")
        let file = try SeattleFile(data: data)
        #expect(file.shifts.count == 1 && file.deliveryReports != nil && file.planning == nil)
        let before = String(decoding: data, as: UTF8.self)
        for (key, replacement) in [
            ("homer.seattle/6", "homer.seattle/7"),
            ("ac450000-5254-427a-8230-000000000017", "a0300000-5254-427a-8230-000000000017"),
            (#""chargedAmount""#, #""baseAmount""#), (#""retired": ["#, #""retired": [], "retired": ["#),
            (#""activity": "pause""#, #""activity": "work""#),
            (#""activity": "drive""#, #""activity": "end""#),
            (#""source": "entered""#, #""source": "clock""#),
            (#""source": "clock""#, #""source": "logged""#),
            (#""offset": -480"#, #""offset": 1"#),
            (#""offset": -480"#, #""offset": -480, "detail": "Private note""#),
            (#""offset": -480"#, #""offset": -900"#),
            (#""increment": null"#, #""increment": 15"#),
            (#""chargedMinutes": 210"#, #""chargedMinutes": 210.25"#),
            (#""workers": null"#, #""workers": 3"#),
            (#""outside": 0"#, #""outside": 1441"#),
            (#""varies": false"#, #""varies": true"#),
            (#""wait": "unknown""#, #""wait": "maybe""#),
            ("2027-01-08T20:37:00.000Z", "2027-01-08T19:37:00.000Z"),
        ] {
            #expect(before.contains(key), "\(key)")
            let value = before.replacingOccurrences(of: key, with: replacement)
            #expect(throws: SeattleFileError.self, "\(key)") { try SeattleFile(data: Data(value.utf8)) }
        }
        var wire = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var rows = try #require(wire["shifts"] as? [[String: Any]])
        var log = try #require(rows[0]["shift"] as? [String: Any])
        log["offerId"] = rows[0]["id"]
        rows[0]["shift"] = log
        wire["shifts"] = rows
        #expect(throws: SeattleFileError.reference) {
            try SeattleFile(data: JSONSerialization.data(withJSONObject: wire))
        }
        wire["shifts"] = []
        #expect(throws: SeattleFileError.self) { try SeattleFile(data: JSONSerialization.data(withJSONObject: wire)) }
    }

    @Test func onePrivateShiftAndMaximumLengthReport() async throws {
        let file = try SeattleFile(data: bytes())
        let selected = try CrewReview(file.shifts[0].shift)
        let data = try await CrewPDF.prepare(selected)
        let text = try check(data, name: "one-shift")
        for token in [
            "12:28", "12:30", "Corrected", "Entered later", "Earlier 1", "153 min", "205 min", "$630.00", "$180.00",
            "$540.00", "$585.00",
        ] {
            #expect(text.contains(token), "\(token)")
        }
        for token in [
            "13:15", "Private dispatch", "Example", "Tacoma", "Café", "7,250.01", "5,335.02",
            file.shifts[0].id.uuidString,
        ] {
            #expect(!text.contains(token), "\(token)")
        }
        let marks = try (0..<64).map { n in
            let activity: CrewStampActivity = n == 63 ? .end : n % 2 == 0 ? .work : .wait
            return try CrewStamp.capture(
                activity, now: Date(timeIntervalSince1970: 1_800_000_000 + Double(n * 60)), zone: .gmt)
        }
        let long = try CrewReview(.init(part: .packing, offerId: nil, marks: marks, retired: marks, bill: .blank))
        let body = try check(CrewPDF.render(long), name: "long-shift")
        #expect(body.contains("Earlier 64") && body.contains("64 · Finished"))
    }

    private func check(_ data: Data, name: String) throws -> String {
        let pdf = try #require(PDFDocument(data: data))
        #expect((1...16).contains(pdf.pageCount))
        var body = ""
        for i in 0..<pdf.pageCount {
            let page = try #require(pdf.page(at: i))
            let rect = page.bounds(for: .mediaBox)
            #expect(rect.size == CGSize(width: 612, height: 792))
            #expect(page.annotations.isEmpty)
            let text = try #require(page.string)
            #expect(text.contains("Crew time") && text.contains("\(i+1) / \(pdf.pageCount)"))
            for line in page.selection(for: rect)?.selectionsByLine() ?? [] {
                let box = line.bounds(for: page)
                #expect(box.minX > 35 && box.maxX < 577 && box.minY > 35 && box.maxY < 763)
            }
            body += text + "\n"
        }
        if let dir = ProcessInfo.processInfo.environment["HOMER_TEST_HOME_COPIES"] {
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".pdf"))
        }
        return body
    }
}
