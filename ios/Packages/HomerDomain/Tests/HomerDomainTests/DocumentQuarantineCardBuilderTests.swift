import Foundation
import Testing

@testable import HomerDomain

// Deliverable 3 (testflight-review-flows.md): quarantine card states - the plain-language reason
// and whether "Try again" shows, for every `lastError` string `AppEnvironment.ingestDocument`'s
// catch block can actually record.

@Test func tooLongMapsToATooLargeReasonWithNoRetry() {
    #expect(DocumentQuarantineCardBuilder.reason(lastError: "tooLong") == .tooLarge)
    #expect(DocumentQuarantineCardBuilder.reason(lastError: "tooLong").canRetry == false)
}

@Test func unreadablePDFMapsToAnUnreadableReasonWithNoRetry() {
    #expect(DocumentQuarantineCardBuilder.reason(lastError: "unreadablePDF") == .unreadable)
    #expect(DocumentQuarantineCardBuilder.reason(lastError: "unreadablePDF").canRetry == false)
}

@Test func emptyDocumentMapsToAnEmptyDocumentReasonWithNoRetry() {
    #expect(DocumentQuarantineCardBuilder.reason(lastError: "emptyDocument") == .emptyDocument)
    #expect(DocumentQuarantineCardBuilder.reason(lastError: "emptyDocument").canRetry == false)
}

@Test func anUnrecognizedErrorMapsToTheOtherReasonWhichCanRetry() {
    #expect(DocumentQuarantineCardBuilder.reason(lastError: "Error Domain=NSCocoaErrorDomain Code=4") == .other)
    #expect(DocumentQuarantineCardBuilder.reason(lastError: "Error Domain=NSCocoaErrorDomain Code=4").canRetry == true)
}

@Test func aMissingLastErrorStillFallsBackToOther() {
    #expect(DocumentQuarantineCardBuilder.reason(lastError: nil) == .other)
}

@Test func everyReasonHasANonEmptyExplanation() {
    for reason in [DocumentQuarantineCardBuilder.Reason.tooLarge, .unreadable, .emptyDocument, .other] {
        #expect(!reason.explanation.isEmpty)
    }
}

@Test func cardNamesNoFileSinceNoneIsEverKnown() {
    let documentId = UUID()
    let card = DocumentQuarantineCardBuilder.card(documentId: documentId, lastError: "tooLong")
    #expect(card.documentId == documentId)
    #expect(card.title == "We couldn't import this file")
    #expect(card.explanation == DocumentQuarantineCardBuilder.Reason.tooLarge.explanation)
    #expect(card.canRetry == false)
}

@Test func cardForAnOtherReasonOffersRetry() {
    let card = DocumentQuarantineCardBuilder.card(documentId: UUID(), lastError: "some transient failure")
    #expect(card.canRetry == true)
}
