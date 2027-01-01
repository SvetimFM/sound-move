#if DEBUG
import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import Testing
@testable import HomerData

@Suite struct SeattleHomeCopyTests {
    let day = CalendarDate(year: 2028, month: 2, day: 29)
    let clock = HLCGenerator()
    let device = UUID()

    func command() -> CommandContext { .init(deviceId: device, hlcGenerator: clock, occurredAt: day.noon()) }

    @Test func sameSelectionWithAndWithoutSensitiveColumns() async throws {
        let store = try HouseholdStore()
        try store.append(Commands.createHousehold(context: command()))
        let id = try SeattleDemo.seed(.home, store: store, today: day, context: command)
        let b = try #require(try store.moveBoard(id: id))
        var draft = HomeInventoryDraft(b)
        draft.purpose = .coverage
        let kitchen = try #require(draft.source.rooms.first { $0.name == "Kitchen" })
        draft.selected = kitchen.keys
        let minimum = try draft.copy(on: b, day: day)
        let basicData = try await HomeInventoryPDF.prepare(minimum)
        let basic = try checkInventoryCopy(basicData, name: "basic")
        #expect(minimum.pieces == 7 && basic.contains("2028-02-29") && basic.contains("Refrigerator"))
        #expect(basic.contains("Café plates") && basic.contains("1 reported damaged"))
        for value in ["DEMO-", "1,338", "Kitchen", "Rainier", "Washer", "Example Works", "Private", "Price"] {
            #expect(!basic.contains(value))
        }
        draft.selected = Set(draft.source.lines.map(\.id))
        draft.fields = Set(HomeCopyField.allCases)
        draft.confirmed = true
        let copy = try draft.copy(on: b, day: day)
        #expect(copy.pieces == 8)
        let data = try HomeInventoryPDF.render(copy)
        let selected = try checkInventoryCopy(data, name: "home")
        for value in ["Kitchen", "Washer", "DEMO-W-033", "$750.00", "DEMO-R-013", "$1,338.56", "Rainier 320",
                      "2029-02-28", "Added later", "Example Works", "COVERAGE REVIEW"] {
            #expect(selected.contains(value), "Expected \(value)")
        }
        for value in ["Private", "damage list", "drawer", "maintenance instructions", "Bellevue", id.uuidString] {
            #expect(!selected.contains(value))
        }
        let original = try #require(b.additions.first)
        let review = try store.reviewRemoval(of: original)
        try store.removeItem(review, including: [], context: command())
        let after = try #require(try store.moveBoard(id: id))
        #expect(!draft.source.matches(after))
        #expect(throws: InventoryCopyError.changed) { try draft.copy(on: after, day: day) }
        #expect(after.observations == b.observations && after.items == b.items)
    }

    @Test func wideLabelsAndLongSerialStayTogetherWithNoTruncation() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.act(.stage(.closed))
        for number in 1...5 {
            var input = try HomeAcquisition(h.board)
            input.line = .init("Cámara \(number) " + String(repeating: "W", count: 176) + " ENDNAME\(number)", size: .small)
            input.fields.room = String(repeating: "Wide ", count: 14) + "Room"
            input.fields.manufacturer = String(repeating: "W", count: 90) + " MAKER"
            input.fields.model = String(repeating: "M", count: 90) + " MODEL"
            input.fields.serial = String(repeating: "N", count: 90) + " SERIAL\(number)"
            input.fields.price = "9999999.99"
            input.fields.purchased = day
            input.fields.warranty = day.shifted(365)
            input.confirmed = true
            try h.store.saveHomeChange(.acquire(input), context: command())
        }
        let b = try h.board
        var draft = HomeInventoryDraft(b)
        draft.purpose = .service
        draft.selected = Set(draft.source.lines.map(\.id))
        draft.fields = Set(HomeCopyField.allCases)
        draft.confirmed = true
        let data = try HomeInventoryPDF.render(draft.copy(on: b, day: day))
        _ = try checkInventoryCopy(data, name: "long")
        let doc = try #require(PDFDocument(data: data))
        #expect(doc.pageCount > 1)
        for number in 1...5 {
            let pages = (0..<doc.pageCount).compactMap { doc.page(at: $0)?.string }
            let match = try #require(pages.first { $0.contains("ENDNAME\(number)") })
            #expect(match.contains("SERIAL\(number)") && match.contains("MAKER") && match.contains("MODEL"))
            #expect(match.contains("$9,999,999.99"))
        }
    }
}

@discardableResult
func checkInventoryCopy(_ data: Data, name: String) throws -> String {
    let pdf = try #require(PDFDocument(data: data))
    #expect(pdf.pageCount > 0 && !pdf.isLocked)
    var text = ""
    for index in 0..<pdf.pageCount {
        let sheet = try #require(pdf.page(at: index))
        let rect = sheet.bounds(for: .mediaBox)
        #expect(rect.size == CGSize(width: 612, height: 792))
        #expect(sheet.annotations.isEmpty)
        let body = try #require(sheet.string)
        #expect(body.contains("Home inventory") && body.contains("\(index + 1) / \(pdf.pageCount)"))
        for line in sheet.selection(for: rect)?.selectionsByLine() ?? [] {
            let box = line.bounds(for: sheet)
            #expect(box.minX > 35 && box.maxX < 577 && box.minY > 35 && box.maxY < 763)
        }
        text += body + "\n"
    }
    if let dir = ProcessInfo.processInfo.environment["HOMER_TEST_HOME_COPIES"] {
        try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".pdf"))
    }
    return text
}
#endif
