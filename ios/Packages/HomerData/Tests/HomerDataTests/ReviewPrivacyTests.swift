import Foundation
import HomerContracts
import Testing

/// Find a private document value in the saved event. A short code can
/// occur by chance in an ID or the logical clock. Exempt only a known
/// value in its metadata field, never a UUID-shaped note or a free-form ID.
func reviewFields(containing marker: String, in event: EventEnvelope, references: [UUID]) throws -> Set<String> {
    let generated = [event.id, event.householdId, event.streamId, event.deviceId, event.causationId, event.correlationId]
    return try reviewFields(containing: marker, in: HomerJSON.encoder.encode(event),
                            identifiers: Set(generated + references), clock: event.hlc)
}

private func reviewFields(containing marker: String, in data: Data, identifiers: Set<UUID>, clock: String) throws
    -> Set<String>
{
    let identifierFields: Set<String> = [
        "id", "householdId", "streamId", "deviceId", "causationId", "correlationId",
        "event.moveId", "event.documentId", "event.baselineId",
        "provenance[].source.id", "provenance[].extractor.runId",
    ]
    var matches = Set<String>()
    func visit(_ value: Any, _ field: String) {
        if let object = value as? [String: Any] {
            for (name, item) in object {
                let path = field.isEmpty ? name : field + "." + name
                if name.contains(marker) { matches.insert(path) }
                visit(item, path)
            }
        } else if let array = value as? [Any] {
            for item in array { visit(item, field + "[]") }
        } else {
            let text = String(describing: value)
            guard text.contains(marker) else { return }
            if field == "hlc", text == clock { return }
            if identifierFields.contains(field), let id = UUID(uuidString: text), identifiers.contains(id) { return }
            matches.insert(field)
        }
    }
    visit(try JSONSerialization.jsonObject(with: data), "")
    return matches
}

@Suite struct ReviewPrivacyTests {
    @Test func aKnownIDOnlyExplainsTheDigitsInAnIdentifierField() throws {
        let id = try #require(UUID(uuidString: "B79046CE-1324-45E7-8D7B-FDB201001290"))
        let clock = "001798620961324:00000"
        let input = """
        {
          "deviceId": "\(id.uuidString.lowercased())", "hlc": "\(clock)",
          "event": {
            "documentId": "\(id.uuidString)", "terms": {
              "note": "press 1324 outside", "reference": "\(id.uuidString)", "number": 1324
            }
          },
          "provenance": [
            {"extractor": {"runId": "\(id.uuidString)"}, "source": {"id": "1324", "locator": {"quote": "1324"}}},
            {"extractor": {"runId": "A7113D0F-1324-48C0-AD2E-267AD8F45500"}}
          ]
        }
        """
        let fields = try reviewFields(containing: "1324", in: Data(input.utf8), identifiers: [id], clock: clock)
        #expect(fields == [
            "event.terms.note", "event.terms.reference", "event.terms.number",
            "provenance[].source.id", "provenance[].source.locator.quote", "provenance[].extractor.runId",
        ])
    }
}
