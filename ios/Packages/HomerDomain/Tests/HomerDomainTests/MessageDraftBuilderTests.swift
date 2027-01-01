import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

/// docs/briefs/phase-2c-questions-to-send.md exit criteria: "the draft for each flag rule and
/// check note; deduplication and ordering; unticking; no street address or class E data in any
/// draft...; a missing mover name, quote number or date window; the email pre-fill only from a
/// stated fact."
private let origin = Address(
    line1: "742 Evergreen Terrace", line2: nil, city: "Seattle", region: "WA",
    postalCode: "98101", country: "US", latitude: nil, longitude: nil,
)
private let destination = Address(
    line1: "233 S Wacker Dr", line2: "Unit 9", city: "Chicago", region: "IL",
    postalCode: "60606", country: "US", latitude: nil, longitude: nil,
)
private let documentReceivedAt = ISO8601DateFormatter().date(from: "2026-11-02T15:10:00Z")!

private func move(dateWindow: DateWindow? = nil) -> MoveProjection {
    MoveProjection(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: dateWindow, captureIntent: nil)
}

private func household(name: String? = nil) -> HouseholdProjection {
    HouseholdProjection(id: UUID(), name: name)
}

private func effective(_ extraction: QuoteExtraction) -> EffectiveQuoteExtraction {
    EffectiveQuoteExtraction(extraction: extraction, verifiedFactPaths: [])
}

private func draft(
    quote: QuoteExtraction = makeQuote(totalCents: 100_000),
    flags: [QuoteRiskFlag] = [],
    checkNotes: [QuoteRiskCheckNote] = [],
    move: MoveProjection = move(),
    household: HouseholdProjection = household(),
) -> MessageDraftContent {
    MessageDraftBuilder.draft(
        extraction: effective(quote), flags: flags, checkNotes: checkNotes, move: move,
        originAddress: origin, destinationAddress: destination, household: household, documentReceivedAt: documentReceivedAt,
    )
}

// MARK: - A template per flag rule (every rule produces 1-3 mover-facing questions)

@Test(arguments: QuoteRiskRule.allCases)
func everyFlagRuleProducesOneToThreeQuestionsPhrasedAsQuestions(rule: QuoteRiskRule) {
    let flag = QuoteRiskFlag(rule: rule, severity: .medium, explanation: "explanation", source: .quoteFact("total"))
    let content = draft(flags: [flag])
    #expect((1...3).contains(content.questions.count))
    #expect(content.questions.allSatisfy { $0.text.hasSuffix("?") })
    #expect(content.questions.allSatisfy { $0.rule == rule })
}

@Test(arguments: [
    (InventoryGapsTrigger.missingItems, 1),
    (InventoryGapsTrigger.boxShortfall, 1),
    (InventoryGapsTrigger.both, 2),
])
func inventoryGapsFlagQuestionCountMatchesItsTrigger(trigger: InventoryGapsTrigger, expectedCount: Int) {
    let flag = QuoteRiskFlag(rule: .inventoryGaps, severity: .high, explanation: "x", source: .inventoryMatch(trigger))
    let content = draft(flags: [flag])
    #expect(content.questions.count == expectedCount)
}

// MARK: - A template per check note

@Test(arguments: QuoteRiskRule.allCases)
func everyCheckNoteRuleProducesOneQuestionPhrasedAsAQuestion(rule: QuoteRiskRule) {
    let note = QuoteRiskCheckNote(rule: rule, factPaths: ["total"], note: "check this")
    let content = draft(checkNotes: [note])
    #expect(content.questions.count == 1)
    #expect(content.questions[0].text.hasSuffix("?"))
    #expect(content.questions[0].rule == rule)
}

// MARK: - Deduplication

@Test func duplicateQuestionTextFromTwoFlagsOfTheSameRuleCollapsesToOne() {
    let flagA = QuoteRiskFlag(rule: .inventoryGaps, severity: .high, explanation: "a", source: .inventoryMatch(.missingItems))
    let flagB = QuoteRiskFlag(rule: .inventoryGaps, severity: .high, explanation: "b", source: .inventoryMatch(.missingItems))
    let content = draft(flags: [flagA, flagB])
    #expect(content.questions.count == 1)
}

@Test func aFlagAndACheckNoteForDifferentRulesBothSurvive() {
    let flag = QuoteRiskFlag(rule: .noTotalStated, severity: .medium, explanation: "x", source: .quoteFact("total"))
    let note = QuoteRiskCheckNote(rule: .brokerOnly, factPaths: ["vendor.role"], note: "check this")
    let content = draft(flags: [flag], checkNotes: [note])
    #expect(content.questions.count == 2)
    #expect(Set(content.questions.map(\.rule)) == [.noTotalStated, .brokerOnly])
}

// MARK: - Ordering by severity

@Test func questionsAreOrderedCriticalBeforeHighBeforeMedium() {
    let flags = [
        QuoteRiskFlag(rule: .noTotalStated, severity: .medium, explanation: "x", source: .quoteFact("total")),
        QuoteRiskFlag(rule: .vendorNotAuthorizedOrOutOfService, severity: .critical, explanation: "x", source: .vendorRegistration("operatingStatus")),
        QuoteRiskFlag(rule: .lineItemsDontAddUp, severity: .high, explanation: "x", source: .quoteFact("total")),
    ]
    let content = draft(flags: flags)
    let severities = content.questions.map(\.severity)
    #expect(severities == severities.sorted())
    #expect(Set(severities) == [.critical, .high, .medium])
    #expect(severities.first == .critical)
    #expect(severities.last == .medium)
}

@Test func aCheckNotesIntrinsicSeverityRanksAgainstFlagsFromOtherRules() {
    // `highDeposit`'s check note is intrinsically `.medium`; `vendorNotAuthorizedOrOutOfService`
    // is always `.critical` as a flag. Every critical question must still rank before it.
    let flags = [QuoteRiskFlag(rule: .vendorNotAuthorizedOrOutOfService, severity: .critical, explanation: "x", source: .vendorRegistration("operatingStatus"))]
    let notes = [QuoteRiskCheckNote(rule: .highDeposit, factPaths: ["deposit", "total"], note: "check this")]
    let content = draft(flags: flags, checkNotes: notes)
    #expect(content.questions.last?.rule == .highDeposit)
    #expect(content.questions.dropLast().allSatisfy { $0.rule == .vendorNotAuthorizedOrOutOfService })
}

// MARK: - Unticking (the user keeps only some questions before sending)

@Test func bodyIncludesOnlyTheSelectedQuestionsInTheirOriginalOrder() {
    // Three single-question rules (unlike `vendorNotAuthorizedOrOutOfService`, which alone
    // produces two), so this test's question count is exact and the unticking math is simple.
    let flags = [
        QuoteRiskFlag(rule: .lineItemsDontAddUp, severity: .high, explanation: "x", source: .quoteFact("total")),
        QuoteRiskFlag(rule: .identifierMismatch, severity: .high, explanation: "x", source: .vendorRegistration("mcNumbers")),
        QuoteRiskFlag(rule: .noTotalStated, severity: .medium, explanation: "x", source: .quoteFact("total")),
    ]
    let content = draft(flags: flags)
    #expect(content.questions.count == 3)

    // Unticking the middle (high-severity) question.
    let keep = Set([content.questions[0].id, content.questions[2].id])
    let body = content.body(selectedQuestionIds: keep)
    #expect(body.contains(content.questions[0].text))
    #expect(!body.contains(content.questions[1].text))
    #expect(body.contains(content.questions[2].text))
    // Still numbered 1, 2 - not 1, 3 - since only the kept questions are rendered at all.
    #expect(body.contains("1. \(content.questions[0].text)"))
    #expect(body.contains("2. \(content.questions[2].text)"))
}

@Test func untickingEveryQuestionLeavesAGreetingAndCloseWithNoNumberedList() {
    let flag = QuoteRiskFlag(rule: .noTotalStated, severity: .medium, explanation: "x", source: .quoteFact("total"))
    let content = draft(flags: [flag])
    let body = content.body(selectedQuestionIds: [])
    #expect(!body.contains("1."))
    #expect(body.contains(content.greeting))
    #expect(body.contains(content.close))
}

// MARK: - No street address or class E data in any draft

@Test func bodyNeverIncludesAStreetAddressEvenWithFullAddressesOnHand() {
    let content = draft()
    let body = content.body(selectedQuestionIds: Set(content.questions.map(\.id)))
    #expect(!body.contains("742 Evergreen Terrace"))
    #expect(!body.contains("233 S Wacker"))
    #expect(!body.contains("98101"))
    #expect(!body.contains("60606"))
    #expect(body.contains("Seattle, WA"))
    #expect(body.contains("Chicago, IL"))
}

@Test func bodyRedactsClassEContentDefensivelyEvenFromTheGreeting() {
    // Defense in depth (docs/architecture/privacy-and-security.md): nothing in today's template
    // ever carries class E content, but `body(selectedQuestionIds:)` still runs
    // `ClassERedaction` on its result - this proves that wiring actually redacts, using a vendor
    // name a document is free to state (an unlikely one, but the mover's own stated name is not
    // itself a trusted-safe string).
    let quote = makeQuote(totalCents: 100_000, vendorName: "Gate code: 4521 Movers")
    let content = draft(quote: quote)
    let body = content.body(selectedQuestionIds: [])
    #expect(!body.contains("4521"))
    #expect(body.contains("[REDACTED]"))
}

// MARK: - A missing mover name, quote number or date window

@Test func aMissingMoverNameFallsBackToAGenericGreetingAndSubject() {
    let quote = makeQuote(totalCents: 100_000, vendorName: nil)
    let content = draft(quote: quote)
    #expect(content.greeting == "Hello,")
    #expect(content.subject == "Questions about your quote")
}

@Test func aStatedMoverNamePersonalizesTheGreetingAndSubject() {
    let quote = makeQuote(totalCents: 100_000, vendorName: "Smith Movers LLC")
    let content = draft(quote: quote)
    #expect(content.greeting == "Hi Smith Movers LLC,")
    #expect(content.subject.contains("Smith Movers LLC"))
}

@Test func thereIsNoQuoteNumberFactSoTheMoveLineAlwaysFallsBackToTheDocumentsReceivedDate() {
    let content = draft()
    #expect(content.moveLine.contains("Nov 2, 2026"))
    #expect(!content.moveLine.localizedCaseInsensitiveContains("quote #"))
}

@Test func aMissingDateWindowOmitsItFromTheMoveLineButKeepsTheRestOfTheSentence() {
    let content = draft(move: move(dateWindow: nil))
    #expect(content.moveLine.contains("Seattle, WA"))
    #expect(content.moveLine.contains("Chicago, IL"))
    #expect(content.moveLine.contains("regarding the quote you sent us on"))
    #expect(!content.moveLine.contains("around"))
}

@Test func aStatedDateWindowIsIncludedInTheMoveLine() {
    let window = DateWindow(earliestOn: CalendarDate(year: 2026, month: 11, day: 15), latestOn: CalendarDate(year: 2026, month: 11, day: 15), flexibility: .flexible)
    let content = draft(move: move(dateWindow: window))
    #expect(content.moveLine.contains("around Nov 15, 2026"))
}

// MARK: - Email pre-fill only from a stated fact

@Test func recipientEmailIsNilWhenTheQuoteStatesNoEmailFact() {
    // `QuoteExtraction` has no vendor-email fact today (see `MessageDraftContent.recipientEmail`'s
    // own doc comment) - this is the only reachable branch right now, and it must stay honest:
    // never a fabricated address.
    let content = draft()
    #expect(content.recipientEmail == nil)
}

// MARK: - The close uses the household's own name when it has one

@Test func theCloseUsesTheHouseholdsNameWhenSet() {
    let content = draft(household: household(name: "The Allen Household"))
    #expect(content.close == "Thanks for your time,\nThe Allen Household")
}

@Test func theCloseFallsBackToAGenericSignoffWithNoHouseholdName() {
    let content = draft(household: household(name: nil))
    #expect(content.close == "Thanks for your time.")
}

/// Review of PR #35: what leaves the sheet (commit and Mail) is the finalized, redacted text.
@Test func finalizedBodyRedactsAnAccessCodeAndSaysItDid() {
    let finalized = FinalizedMessageBody.finalize("Gate code: 4521. Are you the carrier?")
    #expect(!finalized.text.contains("4521"))
    #expect(finalized.removedAccessCode)
}

@Test func finalizedBodyLeavesOrdinaryTextAloneAndSaysNothing() {
    let text = "Hi,\n\n1. Are you the carrier?\n\nThanks."
    let finalized = FinalizedMessageBody.finalize(text)
    #expect(finalized.text == text)
    #expect(!finalized.removedAccessCode)
}

/// Security review of PR #35: the user's own edits never go into the stored message.
@Test func anUneditedPreviewIsStoredAsIsAndNotMarkedEdited() {
    let content = draft(flags: [QuoteRiskFlag(rule: .noTotalStated, severity: .medium, explanation: "x", source: .quoteFact("total"))])
    let ids = Set(content.questions.map(\.id))
    let preview = content.body(selectedQuestionIds: ids)
    let committed = content.committedBody(selectedQuestionIds: ids, editedText: preview + "\n")
    #expect(committed.body == preview)
    #expect(!committed.userEdited)
}

@Test func anEditedPreviewStoresTheTemplateAndMarksItEdited() {
    let content = draft(flags: [QuoteRiskFlag(rule: .noTotalStated, severity: .medium, explanation: "x", source: .quoteFact("total"))])
    let ids = Set(content.questions.map(\.id))
    let preview = content.body(selectedQuestionIds: ids)
    let edited = preview + "\nThe code is 4521, use it at the gate."
    let committed = content.committedBody(selectedQuestionIds: ids, editedText: edited)
    #expect(committed.body == preview)
    #expect(committed.userEdited)
    #expect(!committed.body.contains("4521"))
}

@Test func theFinalizedSubjectIsRedacted() {
    let content = draft(flags: [])
    #expect(content.finalizedSubject == ClassERedaction.redactClassE(content.subject))
}

@Test func legacyAddressAndExtractedContactDetailsCannotEnterADraftAsACityOrName() {
    let unsafe = Address(line1: "", line2: nil, city: "Elm Street", region: "Unit B", postalCode: "",
                         country: "US", latitude: nil, longitude: nil)
    let content = MessageDraftBuilder.draft(
        extraction: effective(makeQuote(totalCents: 12_000, vendorName: "Crew 206.555.0140")),
        flags: [], checkNotes: [], move: move(), originAddress: unsafe, destinationAddress: destination,
        household: household(), documentReceivedAt: documentReceivedAt)
    #expect(content.vendorName == nil && content.greeting == "Hello,")
    #expect(!content.finalizedSubject.contains("0140"))
    #expect(content.moveLine.contains("moving to Chicago, IL"))
    #expect(!content.moveLine.contains("Elm") && !content.moveLine.contains("Unit B"))
    let masked = draft(quote: makeQuote(totalCents: 4500, vendorName: "Door code: 1219 Movers"))
    #expect(masked.vendorName?.contains("1219") != true)
}
