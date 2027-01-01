import Foundation
import HomerContracts
import HomerData
import HomerDomain
import Testing

@Suite struct RoomListFileTests {
    @Test func onlySmallRegularUTF8FilesBecomeSourceText() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let file = dir.appendingPathComponent("Private name.CSV")
        let sample = RoomList.sample.replacingOccurrences(of: "\n", with: "\r\n")
        try Data(sample.utf8).write(to: file)
        let result = try RoomListReader(file)
        #expect(result.text == RoomList.sample && result.format == .csv)
        #expect(!String(reflecting: result).contains("Private name"))
        let symlink = dir.appendingPathComponent("Link.csv")
        try fm.createSymbolicLink(at: symlink, withDestinationURL: file)
        #expect(throws: RoomListError(.encoding)) { try RoomListReader(symlink) }
        let directory = dir.appendingPathComponent("Directory.txt")
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        #expect(throws: RoomListError(.encoding)) { try RoomListReader(directory) }
        #expect(throws: RoomListError(.encoding)) { try RoomListReader(URL(string: "https://example.com/input.csv")!) }
        #expect(throws: RoomListError(.encoding)) { try RoomListReader(dir.appendingPathComponent("Input.xlsx")) }
        try Data().write(to: file)
        #expect(throws: RoomListError(.empty)) { try RoomListReader(file) }
        for bytes in [Data([0xFF, 0xFE]), Data("Item\u{0}Chair".utf8)] {
            try bytes.write(to: file)
            #expect(throws: RoomListError(.encoding)) { try RoomListReader(file) }
        }
        let tsv = dir.appendingPathComponent("es.tsv")
        try Data("Cuarto\tArtículo\rPatio\tPlanta".utf8).write(to: tsv)
        let selected = try RoomListReader(tsv)
        #expect(selected.format == .tsv)
        #expect(try RoomList.parse(selected.text, format: selected.format).first?.label == "Planta")
        let note = dir.appendingPathComponent("note.txt")
        let lines = Data("Sofá\n".utf8)
        var boundary = lines + Data(repeating: 10, count: RoomList.limit - lines.count)
        try boundary.write(to: note)
        #expect(try RoomListReader(note).text.utf8.count == RoomList.limit)
        boundary.append(10)
        try boundary.write(to: note)
        #expect(throws: RoomListError(.size)) { try RoomListReader(note) }
    }

    @Test func spanishBrowserListKeepsTheEditedGroupAndSeparateLightsOnImport() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        let bytes = try Data(contentsOf: root.appendingPathComponent("schemas/vectors/seattle-rooms.json"))
        let file = try SeattleFile(data: bytes)
        let device = UUID()
        let hlc = HLCGenerator()
        func command() -> CommandContext { .init(deviceId: device, hlcGenerator: hlc) }
        let store = try HouseholdStore()
        let initial = try Commands.createHousehold(context: command())
        try store.append(initial)
        let move = try file.prepare(in: initial[0].streamId, context: command())
        try store.saveSeattleImport(move)
        let b = try #require(try store.moveBoard(id: move.moveID))
        #expect(b.rooms.count == 5 && b.items.count == 5 && b.boxes.count == 1)
        let chairs = try #require(b.items.first { $0.label == "Item 01 · Silla" })
        #expect(chairs.quantity == 6 && chairs.disposition == .move)
        let lamps = b.items.filter { $0.label.hasSuffix(" · Lámpara") }
        #expect(lamps.count == 2 && Set(lamps.map(\.roomId)).count == 1)
        #expect(lamps.filter(\.fragile).count == 1)
        #expect(chairs.volumeRange.lowCuFt == 30 && chairs.volumeRange.highCuFt == 108)
        let second = try RoomListReview(RoomList.parse("Salón:\nLámpara\nComedor:\nSilla"), on: b)
        #expect(second.summary.alreadyListed == [2, 4] && second.summary.duplicates == [2, 4])
        let storage = try #require(b.items.first { $0.disposition == .storage })
        #expect(storage.quantity == 3)
        #expect(b.items.first { $0.label == "Item 04 · Cama" }?.disposition == .donate)
        let box = try #require(b.boxes.first)
        #expect(box.number == 5 && box.contentsSummary == "Platos, tazas" && box.fragile)
        #expect(box.itemIds.isEmpty && box.custodyByPoint.isEmpty)
        let load = Reconciliation(b)
        #expect(load.itemCount.total == 8 && load.boxCount.total == 1 && load.loaded == 0)
        let data = try HomerJSON.encoder.encode(store.pendingEnvelopes())
        #expect(!String(decoding: data, as: UTF8.self).contains("Excluir esto"))
    }
}
