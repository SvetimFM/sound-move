import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private struct PublicFields: Decodable {
    let cities, notCities, business, registration, contact: [String]
}

@Test func publicFieldsAreCheckedAgainAtTheLastCityOnlyBoundary() throws {
    let fields = try VectorFixtures.decode(PublicFields.self, fromVector: "public-fields.json")
    for s in fields.cities {
        #expect(MoveTextPrivacy.city(s), "\(s)")
        #expect(try ReservationInput.city(s) == s)
        #expect(try MoveAddress.locality(city: s, state: "WA").city == s)
    }
    for s in fields.notCities {
        #expect(!MoveTextPrivacy.city(s), "\(s)")
        if s != s.trimmingCharacters(in: .whitespacesAndNewlines) { continue }
        #expect(throws: ReservationInputError.city) { try ReservationInput.city(s) }
        #expect(throws: MoveAddressError.self) { try MoveAddress.locality(city: s) }
    }
    for s in fields.business { #expect(MoveTextPrivacy.publicField(s), "\(s)") }
    for s in fields.registration { #expect(MoveTextPrivacy.publicField(s, registration: true), "\(s)") }
    for s in fields.contact {
        #expect(!MoveTextPrivacy.publicField(s), "\(s)")
        #expect(!MoveTextPrivacy.publicField(s, registration: true), "\(s)")
    }
}

@Test func pastedContactDetailsDoNotFillACompanyFieldOrARegistration() throws {
    let input = "Company: Example (206) 555–0140\nCarrier: crew@example.org\nUSDOT: 2065550140\nTotal: $750.25"
    let quote = try OfferReading(pasted: input)
    #expect(quote.terms.vendor.isEmpty && quote.terms.carrier == nil && quote.terms.identifier == nil)
    #expect(quote.terms.total?.amountCents == 75025)
    let labor = try ReservationReading(pasted: input)
    #expect(labor.terms.vendor.isEmpty && labor.terms.total?.amountCents == 75025)
}

@Test func documentPromptsOmitContactsEvenWithALabelOrAnUnusualSeparator() throws {
    let fields = try VectorFixtures.decode(PublicFields.self, fromVector: "public-fields.json")
    let safe = ["Company: Fictional Movers", "Pickup city: Federal Way", "Total: $1,240.50"]
    for contact in fields.contact where !contact.contains(where: \.isNewline) {
        let text = (["Company: " + contact] + safe).joined(separator: "\n")
        let pdf = DocumentText(text: SpanNormalization.joinPages([text]), pageCount: 1)
        let redacted = ClassERedaction.redact(pdf)
        let reservation = try ReservationDocument(pdf)
        #expect(reservation.lines.map(\.id.line) == [2, 3, 4])
        for input in [redacted.text, redacted.minimizedForClassification().text, reservation.documentText.text] {
            #expect(!input.contains(contact), "\(contact)")
            #expect(safe.allSatisfy { input.contains($0) })
        }
    }
    let records = ["Service window: 2028-02-28 - 2028-02-29", "WA permit: HG123456789012",
                   "MC 123456 / USDOT 1234567", "Total: $4500"].joined(separator: "\n")
    #expect(ClassERedaction.redact(.init(text: records, pageCount: 1)).text == records)
}
