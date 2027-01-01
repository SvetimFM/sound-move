import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct SeattleCopyReaderTests {
    private let sample = "Practice only 🌲 · Mudanza del café"
    private let device = UUID()
    private let clock = HLCGenerator()
    private func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }

    private func bytes(_ path: String = "fixtures/SeattleProtectedCopy/known") throws -> Data {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        return try Data(contentsOf: root.appendingPathComponent("schemas/\(path).json"))
    }

    private func change(_ op: (inout [String: String]) -> Void) throws -> Data {
        var outer = try JSONDecoder().decode([String: String].self, from: bytes())
        op(&outer)
        return try JSONEncoder().encode(outer)
    }

    @Test func independentlyProtectedSeattleDisputeStillNeedsAReviewAndAHousehold() throws {
        let reader = try SeattleCopyReader(data: bytes())
        #expect(reader.plain == nil)
        let original = try #require(try SeattleCopyReader(data: bytes("vectors/seattle-release")).plain)
        let file = try reader.unlock(sample.decomposedStringWithCanonicalMapping)
        #expect(file.version == "5" && original.book == file.book)
        #expect(original.deliveryReports == file.deliveryReports && original.worksheets == file.worksheets)
        #expect(original.planning == file.planning && original.choices == file.choices)
        let db = try HouseholdStore()
        let first = try Commands.createHousehold(context: context())
        let batch = try file.prepare(in: first[0].streamId, context: context())
        let json = String(decoding: try HomerJSON.encoder.encode(batch.events), as: UTF8.self)
        #expect(!json.contains(sample) && !json.contains(SeattleFile.protectedFormat) && !json.contains("AAECAwQF"))
        #expect(throws: SeattleFileError.account) { try db.saveSeattleImport(batch) }
        #expect(try db.moves().isEmpty)
        try db.append(first)
        #expect(try db.moves().isEmpty)
        try db.saveSeattleImport(batch)
        let b = try #require(try db.moveBoard(id: batch.moveID))
        let entry = try #require(b.pendingRelease)
        let report = ReleaseReview(entry, in: b)
        #expect(report.contacts.map(\.value.contact.kind) == [.office, .partial])
        #expect(report.offer?.id == b.selected?.id && b.selected != nil)
        #expect(!file.book.offers.contains { $0.id == b.selected?.id })
        #expect(b.origin?.address.city == "Seattle" && b.destination?.address.city == "Tacoma")
    }

    @Test func theGuidesOwnWebCryptoExportOpensAsTheSameInventoryAndQuotes() throws {
        let raw = try bytes("vectors/seattle-web-protected")
        let direct = try SeattleFile(data: bytes("vectors/seattle-portable"))
        let read = try SeattleCopyReader(data: raw)
        let received = try read.unlock(sample)
        #expect(received.version == "2" && received.book == direct.book)
        #expect(received.worksheets == direct.worksheets)
        #expect(received.origin == direct.origin && received.destination == direct.destination)
    }

    @Test func sameGenericFailureNoDataOnAWrongPasswordOrChangedRecord() throws {
        let reader = try SeattleCopyReader(data: bytes())
        for password in [sample + " ", sample.uppercased()] {
            #expect(throws: SeattleCopyError.unlock) { try reader.unlock(password) }
        }
        for key in ["salt", "nonce", "sealed"] {
            let copy = try change { outer in
                var data = Data(base64Encoded: outer[key]!)!
                data[data.count - 1] ^= 1
                outer[key] = data.base64EncodedString()
            }
            let changed = try SeattleCopyReader(data: copy)
            #expect(throws: SeattleCopyError.unlock) { try changed.unlock(sample) }
        }
        #expect(try reader.unlock(sample).version == "5")
        #expect(throws: SeattleFileError.format) {
            try SeattleCopyReader(data: bytes("fixtures/SeattleBook/example")).unlock(sample)
        }
    }

    @Test func inspectTheWholeEnvelopeBeforePasswordEntry() throws {
        for path in ["missing-required", "label", "parameters", "wrong-size"] {
            let data = try bytes("fixtures/SeattleProtectedCopy/invalid/" + path)
            #expect(throws: SeattleFileError.format) { try SeattleCopyReader(data: data) }
        }
        for (key, value) in [
            ("sealed", "________________________"), ("nonce", "AQID"),
            ("sealed", Data(repeating: 0, count: 16).base64EncodedString()),
            ("salt", "AAECAwQFBgcICQoLDA0ODx=="), ("newField", "invalid"),
        ] {
            let invalid = try change { $0[key] = value }
            #expect(throws: SeattleFileError.format) { try SeattleCopyReader(data: invalid) }
        }
        let duplicate = String(decoding: try bytes(), as: UTF8.self).replacingOccurrences(
            of: #""salt":"#, with: #""\u0073alt":"AAECAwQFBgcICQoLDA0ODw==","salt":"#)
        #expect(throws: SeattleFileError.format) { try SeattleCopyReader(data: Data(duplicate.utf8)) }
        let tooMany = try change {
            $0["sealed"] = Data(repeating: 0, count: SeattleFile.limit + 17).base64EncodedString()
        }
        #expect(throws: SeattleFileError.format) { try SeattleCopyReader(data: tooMany) }
        let top = try change { $0["sealed"] = Data(repeating: 0, count: SeattleFile.limit + 16).base64EncodedString() }
        #expect(try SeattleCopyReader(data: top).plain == nil)
    }

    @Test func passwordLimitsUseNormalizedScalarsWithoutTrimming() throws {
        let good = String(repeating: "🌲", count: 15)
        #expect(try SeattleCopyReader.passwordBytes(good) == Data(good.utf8))
        #expect(try SeattleCopyReader.passwordBytes(" " + sample + " ") == Data((" " + sample + " ").utf8))
        #expect(
            try SeattleCopyReader.passwordBytes(String(repeating: "e\u{301}", count: 256))
                == Data(String(repeating: "é", count: 256).utf8))
        for invalid in [
            "", String(repeating: "🌲", count: 14), String(repeating: " ", count: 50),
            String(repeating: "\u{200B}\u{FEFF}\u{301}\u{a0}", count: 12),
            String(repeating: "a", count: 257), sample + "\r", sample + "\u{0}", sample + "\u{2028}",
        ] {
            #expect(throws: SeattleCopyError.passphrase) { try SeattleCopyReader.passwordBytes(invalid) }
        }
    }

    @Test func pickerReadsOnceAndWillNotFollowAFileLink() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("Synthetic.json")
        let link = dir.appendingPathComponent("Other.json")
        try bytes().write(to: url)
        let file = try SeattleCopyReader(url)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
        #expect(throws: SeattleCopyError.unavailable) { try SeattleCopyReader(link) }
        #expect(throws: SeattleCopyError.unavailable) { try SeattleCopyReader(dir) }
        #expect(throws: SeattleCopyError.unavailable) {
            try SeattleCopyReader(URL(string: "https://example.invalid/file.json")!)
        }
        try Data(repeating: 0, count: SeattleFile.wrappedLimit + 1).write(to: url)
        #expect(throws: SeattleCopyError.size) { try SeattleCopyReader(url) }
        try Data().write(to: url)
        #expect(throws: (any Error).self) { try SeattleCopyReader(url) }
        #expect(try file.unlock(sample).version == "5")
    }
}
