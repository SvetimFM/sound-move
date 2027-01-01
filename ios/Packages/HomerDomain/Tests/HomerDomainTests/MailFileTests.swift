import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct MailFileTests {
    private func fixture(_ name: String = "example") throws -> Data {
        try VectorFixtures.load("schemas/fixtures/SeattleMailFile/\(name).json")
    }

    @Test func mailedStepsPreviewWithoutVerifyingAFiling() throws {
        for (name, expected) in [
            ("example", [MailReviewStep.post, .records]), ("complete", MailReminder.all), ("closed", [.senders]),
        ] {
            let file = try SeattleFile(data: fixture(name))
            #expect(file.version == "10" && file.mail == expected)
            #expect(file.book.done.contains("address") == (expected.count == 3))
            let preview = SeattlePreview(file)
            let rows = preview.records.flatMap(\.lines)
            let line = try #require(rows.first { $0.title == "Mail and address review · \(expected.count) of 3" })
            #expect(line.detail.contains("Records") == expected.contains(.records))
            #expect(line.detail.contains("Senders") == expected.contains(.senders))
            #expect(!line.detail.contains("verified"))
            let family = UUID()
            let device = UUID()
            let clock = HLCGenerator()
            let command = CommandContext(deviceId: device, hlcGenerator: clock)
            let batch = try file.prepare(in: family, context: command)
            let retry = try file.prepare(in: family, context: command)
            #expect(batch.events.map(\.event) == retry.events.map(\.event))
            let checks = batch.events.compactMap { row -> MoveMailReviewed? in
                if case .moveMailReviewed(let value) = row.event { return value }
                return nil
            }
            #expect(checks.count == 1 && checks.first?.steps == expected)
            #expect(checks.first?.whole == false && checks.first?.previousIds == [])
            #expect(
                !batch.events.contains {
                    if case .moveTaskChanged(let task) = $0.event { return task.key == "address" }
                    return false
                })
        }
    }

    @Test func olderPlainReminderKeepsItsMeaning() throws {
        for (dir, name) in [
            ("SeattleBook", "example"), ("SeattleGuide", "example"), ("SeattleServiceFile", "seattle"),
            ("SeattleSeparateFile", "example"),
        ] {
            var parent = try #require(
                JSONSerialization.jsonObject(with: VectorFixtures.load("schemas/fixtures/\(dir)/\(name).json"))
                    as? [String: Any])
            var book = parent["move"] as? [String: Any] ?? parent
            var done = try #require(book["done"] as? [String])
            if !done.contains("address") { done.append("address") }
            book["done"] = done
            if parent["move"] != nil { parent["move"] = book } else { parent = book }
            let file = try SeattleFile(data: JSONSerialization.data(withJSONObject: parent))
            #expect(file.version != "10" && file.mail.isEmpty)
            let list = SeattlePreview(file).records.flatMap(\.lines)
            #expect(list.contains { $0.detail == "Whole reminder checked in the copy. No filing verified." })
            let batch = try file.prepare(in: UUID(), context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
            let reviews = batch.events.compactMap { e -> MoveMailReviewed? in
                if case .moveMailReviewed(let v) = e.event { return v }
                return nil
            }
            #expect(reviews.count == 1 && reviews.first?.whole == true && reviews.first?.steps == [])
        }
    }

    @Test func unknownAnswersDuplicateKeysAndContradictionsNeverOpen() throws {
        let data = try fixture()
        let sample = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let vectors = try #require(
            JSONSerialization.jsonObject(with: VectorFixtures.load("schemas/vectors/address-change.json"))
                as? [String: Any])
        let examples = try #require(vectors["invalid"] as? [Any])
        func reject(_ row: [String: Any]) throws {
            let input = try JSONSerialization.data(withJSONObject: row)
            #expect(throws: SeattleFileError.format) { try SeattleFile(data: input) }
        }
        for value in examples {
            var changed = sample
            changed["mail"] = value
            try reject(changed)
        }
        for (key, value) in [
            ("mail", ["post", "senders", "records"] as Any), ("individual", ["health"]), ("walks", NSNull()),
            ("format", "homer.seattle/9"),
        ] {
            var changed = sample
            changed[key] = value
            try reject(changed)
        }
        var whole = try #require(JSONSerialization.jsonObject(with: fixture("complete")) as? [String: Any])
        whole["mail"] = ["post"]
        try reject(whole)
        var inside = sample
        var book = try #require(sample["move"] as? [String: Any])
        book["mail"] = ["post"]
        inside["move"] = book
        try reject(inside)
        for name in ["missing-required", "empty", "older", "duplicate", "sender", "private"] {
            let invalid = try fixture("invalid/" + name)
            #expect(throws: SeattleFileError.format) { try SeattleFile(data: invalid) }
        }
        let duplicate = String(decoding: data, as: UTF8.self).replacingOccurrences(
            of: "\"mail\":", with: "\"ma\\u0069l\":[],\"mail\":")
        #expect(throws: SeattleFileError.format) { try SeattleFile(data: Data(duplicate.utf8)) }
    }
}
