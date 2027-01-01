import Foundation
import Testing

@testable import HomerDomain

private func flag(_ rule: QuoteRiskRule, _ severity: QuoteRiskSeverity) -> QuoteRiskFlag {
    QuoteRiskFlag(rule: rule, severity: severity, explanation: "explanation", source: .quoteFact("total"))
}

/// Phase 2c (docs/briefs/phase-2c-questions-to-send.md): `attentionCards(from:)` now takes
/// `(documentId, flag)` pairs. Most tests here don't care which document a flag came from, so
/// they tag every flag with the same arbitrary id unless a test is specifically about that
/// pairing.
private let documentA = UUID()

private func tagged(_ flag: QuoteRiskFlag, documentId: UUID = documentA) -> (documentId: UUID, flag: QuoteRiskFlag) {
    (documentId: documentId, flag: flag)
}

@Test func noFlagsProducesNoCards() {
    #expect(AttentionCardBuilder.attentionCards(from: []).isEmpty)
}

@Test func fewerThanThreeFlagsReturnsAllOfThem() {
    let cards = AttentionCardBuilder.attentionCards(from: [tagged(flag(.noTotalStated, .medium))])
    #expect(cards.count == 1)
}

@Test func rankingPutsCriticalBeforeHighBeforeMedium() {
    let flags = [
        tagged(flag(.noTotalStated, .medium)),
        tagged(flag(.vendorNotAuthorizedOrOutOfService, .critical)),
        tagged(flag(.inventoryGaps, .high)),
    ]
    let cards = AttentionCardBuilder.attentionCards(from: flags)
    #expect(cards.map(\.rule) == [.vendorNotAuthorizedOrOutOfService, .inventoryGaps, .noTotalStated])
}

@Test func tiesWithinASeverityKeepTheInputOrder() {
    let flags = [tagged(flag(.brokerOnly, .high)), tagged(flag(.inventoryGaps, .high)), tagged(flag(.lineItemsDontAddUp, .high))]
    let cards = AttentionCardBuilder.attentionCards(from: flags)
    #expect(cards.map(\.rule) == [.brokerOnly, .inventoryGaps, .lineItemsDontAddUp])
}

@Test func atMostThreeCardsEvenWithEveryRuleFlagged() {
    let flags = QuoteRiskRule.allCases.map { tagged(flag($0, .high)) }
    #expect(flags.count > AttentionCardBuilder.maxCards)
    let cards = AttentionCardBuilder.attentionCards(from: flags)
    #expect(cards.count == AttentionCardBuilder.maxCards)
}

@Test func theThreeKeptCardsAreTheMostSevereOnes() {
    let flags = [
        tagged(flag(.noTotalStated, .medium)),
        tagged(flag(.highDeposit, .medium)),
        tagged(flag(.vendorNotAuthorizedOrOutOfService, .critical)),
        tagged(flag(.brokerOnly, .high)),
        tagged(flag(.inventoryGaps, .high)),
    ]
    let cards = AttentionCardBuilder.attentionCards(from: flags)
    #expect(cards.map(\.rule) == [.vendorNotAuthorizedOrOutOfService, .brokerOnly, .inventoryGaps])
}

@Test(arguments: QuoteRiskRule.allCases)
func everyRuleProducesACardWithOneToThreeNonEmptyActionsAndATitle(rule: QuoteRiskRule) {
    let cards = AttentionCardBuilder.attentionCards(from: [tagged(flag(rule, .medium))])
    #expect(cards.count == 1)
    let card = cards[0]
    #expect((1...3).contains(card.actions.count))
    #expect(card.actions.allSatisfy { !$0.isEmpty })
    #expect(!card.title.isEmpty)
    #expect(card.explanation == "explanation")
}

// --- documentId carries through from the input pairing (docs/briefs/phase-2c-questions-to-
// send.md: "Questions to send" on a move-home attention card needs to know which quote it's for)

@Test func theCardsDocumentIdIsTheOneTheFlagWasTaggedWith() {
    let documentId = UUID()
    let cards = AttentionCardBuilder.attentionCards(from: [tagged(flag(.noTotalStated, .medium), documentId: documentId)])
    #expect(cards.first?.documentId == documentId)
}

@Test func rankingAcrossDocumentsKeepsEachCardsOwnDocumentId() {
    let documentX = UUID()
    let documentY = UUID()
    let flags = [
        tagged(flag(.noTotalStated, .medium), documentId: documentX),
        tagged(flag(.vendorNotAuthorizedOrOutOfService, .critical), documentId: documentY),
    ]
    let cards = AttentionCardBuilder.attentionCards(from: flags)
    #expect(cards.map(\.rule) == [.vendorNotAuthorizedOrOutOfService, .noTotalStated])
    #expect(cards.map(\.documentId) == [documentY, documentX])
}

// --- inventoryGaps actions branch on what actually fired (fix round 1, item 4) ------------------

private func inventoryGapsFlag(_ trigger: InventoryGapsTrigger) -> QuoteRiskFlag {
    QuoteRiskFlag(rule: .inventoryGaps, severity: .high, explanation: "explanation", source: .inventoryMatch(trigger))
}

@Test(arguments: [
    (InventoryGapsTrigger.missingItems, ["Ask the mover to re-survey the missing items"]),
    (InventoryGapsTrigger.boxShortfall, ["Get the box count confirmed in writing"]),
    (InventoryGapsTrigger.both, ["Ask the mover to re-survey the missing items", "Get the box count confirmed in writing"]),
])
func inventoryGapsActionsMatchTheTriggerThatFired(trigger: InventoryGapsTrigger, expectedActions: [String]) {
    let cards = AttentionCardBuilder.attentionCards(from: [tagged(inventoryGapsFlag(trigger))])
    #expect(cards.first?.actions == expectedActions)
}

// MARK: - Deliverable 3 (testflight-review-flows.md): moveHomeCards ranks quarantine ahead of
// every risk flag, capped at the section's shared budget

private func quarantineCard(_ documentId: UUID = UUID()) -> DocumentQuarantineCard {
    DocumentQuarantineCardBuilder.card(documentId: documentId, lastError: "some i/o error")
}

@Test func moveHomeCardsWithNeitherKindIsEmpty() {
    #expect(AttentionCardBuilder.moveHomeCards(quarantineCards: [], flaggedDocuments: []).isEmpty)
}

@Test func moveHomeCardsRanksQuarantineAheadOfEveryAttentionCardRegardlessOfSeverity() {
    let cards = AttentionCardBuilder.moveHomeCards(
        quarantineCards: [quarantineCard()], flaggedDocuments: [tagged(flag(.vendorNotAuthorizedOrOutOfService, .critical))],
    )
    #expect(cards.count == 2)
    guard case .quarantine = cards[0] else { Issue.record("expected the quarantine card first"); return }
    guard case .attention = cards[1] else { Issue.record("expected the attention card second"); return }
}

@Test func moveHomeCardsCapsTheCombinedListAtTheSharedBudgetNotEachKindSeparately() {
    let quarantineCards = (0..<3).map { _ in quarantineCard() }
    let flags = QuoteRiskRule.allCases.map { tagged(flag($0, .critical)) }
    let cards = AttentionCardBuilder.moveHomeCards(quarantineCards: quarantineCards, flaggedDocuments: flags)
    #expect(cards.count == AttentionCardBuilder.maxCards)
    // Every slot goes to quarantine cards once there are at least `maxCards` of them - none of
    // the (otherwise critical) risk flags make it in at all.
    #expect(cards.allSatisfy { if case .quarantine = $0 { true } else { false } })
}

@Test func moveHomeCardsFillsRemainingSlotsWithTheMostSevereAttentionCards() {
    let flags = [tagged(flag(.noTotalStated, .medium)), tagged(flag(.vendorNotAuthorizedOrOutOfService, .critical)), tagged(flag(.inventoryGaps, .high))]
    let cards = AttentionCardBuilder.moveHomeCards(quarantineCards: [quarantineCard()], flaggedDocuments: flags)
    #expect(cards.count == AttentionCardBuilder.maxCards)
    let attentionRules = cards.compactMap { card -> QuoteRiskRule? in
        guard case .attention(let attentionCard) = card else { return nil }
        return attentionCard.rule
    }
    #expect(attentionRules == [.vendorNotAuthorizedOrOutOfService, .inventoryGaps])
}

@Test func everyWarningIsReachableAndAHiddenCriticalIssueIsNamed() {
    typealias Cards = AttentionCardBuilder
    let second = UUID()
    let high = tagged(flag(.inventoryGaps, .high))
    let urgent = tagged(flag(.vendorNotAuthorizedOrOutOfService, .critical), documentId: second)
    let also = tagged(flag(.vendorNotAuthorizedOrOutOfService, .critical))
    let medium = tagged(flag(.noTotalStated, .medium), documentId: second)
    let all = [high, urgent, medium, also, tagged(flag(.brokerOnly, .high))]
    for count in 0...7 {
        for prefix in 0...all.count {
            let warnings = (0..<count).map { _ in quarantineCard() }
            let flags = Array(all.prefix(prefix))
            let group = Cards.overview(quarantineCards: warnings, flaggedDocuments: flags)
            let total = count + prefix
            #expect(group.summary.count == min(total, Cards.maxCards))
            #expect(group.summary == Cards.moveHomeCards(quarantineCards: warnings, flaggedDocuments: flags))
            #expect(group.remaining.count == max(0, total - Cards.maxCards))
            #expect((group.moreLabel == nil) == (total <= Cards.maxCards))
            let contents = group.summary + group.remaining
            let docs = contents.compactMap { card -> UUID? in
                if case .attention(let value) = card { return value.documentId }
                return nil
            }
            #expect(docs == flags.sorted { $0.flag.severity < $1.flag.severity }.map(\.documentId))
            let failed = contents.compactMap { card -> UUID? in
                if case .quarantine(let value) = card { return value.documentId }
                return nil
            }
            #expect(failed == warnings.map(\.documentId))
            let severe = flags.filter { $0.flag.severity == .critical }.count
            if count + severe > Cards.maxCards && severe > 0 {
                #expect(group.criticalTitle == "Check the operating status")
            } else {
                #expect(group.criticalTitle == nil)
            }
        }
    }
}
