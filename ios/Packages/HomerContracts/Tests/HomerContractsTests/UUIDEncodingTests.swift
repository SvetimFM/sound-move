import Foundation
import Testing

@testable import HomerContracts

@Test func uuidsEncodeLowercaseEvenFromAnUppercaseLiteral() throws {
    let extractor = Extractor(
        kind: .model,
        task: "extract_quote",
        taskVersion: "1",
        model: "anthropic:claude-sonnet-5",
        promptVersion: "2026-09-01",
        runId: UUID(uuidString: "EDB0F5CF-3C47-4D66-8A4E-F99FD8C81310")
    )

    let encoded = try HomerJSON.encoder.encode(extractor)
    let json = String(decoding: encoded, as: UTF8.self)

    #expect(json.contains("edb0f5cf-3c47-4d66-8a4e-f99fd8c81310"))
    #expect(!json.contains("EDB0F5CF"))
}

@Test func nullableUuidEncodesAsExplicitJsonNullAndLowercaseWhenPresent() throws {
    let withProposal = EventEnvelope(
        id: UUID(uuidString: "EDCCC7F2-A97B-4D02-A73D-A9D4B8761C35")!,
        householdId: UUID(),
        streamType: .household,
        streamId: UUID(),
        hlc: "001790867040000:00000",
        deviceId: UUID(),
        event: .homeAdded(
            HomeAdded(
                type: "home.added",
                homeId: UUID(),
                address: Address(
                    line1: "742 Evergreen Terrace",
                    line2: nil,
                    city: "Springfield",
                    region: "OR",
                    postalCode: "97403",
                    country: "US",
                    latitude: nil,
                    longitude: nil
                ),
                kind: .house
            )
        ),
        schemaVersion: 1,
        actor: Actor(kind: .user, id: nil, displayName: nil),
        // Never [] here: the EventEnvelope schema requires at least one Provenance
        // (minItems: 1). Swift's generated types check structure, types and formats but not
        // value constraints like minItems (schemas/README.md, "Validation in each language"),
        // so this test must supply a valid instance itself rather than lean on a generated
        // guard that doesn't exist.
        provenance: [
            Provenance(
                source: SourceRef(kind: .userInput, id: "505af00d-0a1b-4c81-a33f-f5b971f90b98", locator: nil),
                extractor: Extractor(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil
            )
        ],
        proposalId: UUID(uuidString: "3022A906-0D21-4EE8-B4BA-D833467A0929"),
        causationId: UUID(),
        correlationId: UUID(),
        occurredAt: Date(),
        recordedAt: nil
    )

    let encoded = try HomerJSON.encoder.encode(withProposal)
    let object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any]

    #expect(object?["proposalId"] as? String == "3022a906-0d21-4ee8-b4ba-d833467a0929")
    // `recordedAt` is nullable and absent here, but the key must still be present and
    // explicitly null, not omitted (schemas/README.md rule 5).
    #expect(object?.keys.contains("recordedAt") == true)
    #expect(object?["recordedAt"] is NSNull)
}

@Test func uppercaseUUIDsInAnOlderListAreReadableAndRepeatedWritesStayLowercase() throws {
    let value = try #require(UUID(uuidString: "AE532102-DFB8-4132-915F-482A6D2F3A11"))
    let other = try #require(UUID(uuidString: "D8529A8D-7C2B-4806-AF73-F0A69A9D7E81"))
    let sheet = MoveCostSheet(
        title: "Van", method: .rental, offerId: nil, reservationIds: [value, other],
        lines: [], checked: [], aligned: false)
    let canonical = try HomerJSON.encoder.encode(sheet)
    let object = try JSONSerialization.jsonObject(with: canonical) as? [String: Any]
    #expect(object?["reservationIds"] as? [String] == [value.uuidString.lowercased(), other.uuidString.lowercased()])
    let prior = String(decoding: canonical, as: UTF8.self)
        .replacingOccurrences(of: value.uuidString.lowercased(), with: value.uuidString)
    let decoded = try HomerJSON.decoder.decode(MoveCostSheet.self, from: Data(prior.utf8))
    #expect(decoded == sheet)
    #expect(try HomerJSON.encoder.encode(decoded) == canonical)
}
