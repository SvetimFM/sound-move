import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

// --- Synonym table: table-driven over the brief's examples plus the box/bed disambiguation -----

@Test(arguments: [
    ("Couch", "sofa"), ("Sofa", "sofa"), ("Sectional", "sofa"), ("Loveseat", "sofa"),
    ("Dresser", "dresser"), ("Chest", "dresser"), ("Bureau", "dresser"), ("Chest of drawers", "dresser"),
    ("Bed", "bed"), ("Mattress", "bed"), ("Box spring", "bed"), ("Boxspring, queen", "bed"),
    ("TV", "tv"), ("Television", "tv"), ("Flat screen TV", "tv"),
    ("Boxes - books", "box"), ("Carton", "box"), ("6 boxes, misc", "box"), ("Totes", "box"),
    ("Treadmill", "treadmill"),
])
func synonymsResolveToTheirConcept(label: String, expectedConcept: String) {
    #expect(QuoteInventoryMatcher.concept(for: label) == expectedConcept)
}

@Test func boxSpringResolvesToBedNotToTheBoxesConcept() {
    // The one real ambiguity the synonym table has to get right: "box spring" must not be
    // counted as a moving box just because it starts with the word "box".
    #expect(QuoteInventoryMatcher.concept(for: "Box spring") != QuoteInventoryMatcher.concept(for: "Boxes - books"))
}

@Test func unknownItemsOnlyMatchIdenticalNormalizedText() {
    #expect(QuoteInventoryMatcher.concept(for: "Lamp") == QuoteInventoryMatcher.concept(for: "Lamps"))
    #expect(QuoteInventoryMatcher.concept(for: "Lamp") != QuoteInventoryMatcher.concept(for: "Rug"))
}

// --- Head-noun matching: a synonym matches the label's head noun only, never a word earlier in
// the label (fix round 1, item 2) -----------------------------------------------------------------

@Test(arguments: [
    ("TV stand", "tv"), ("chest freezer", "dresser"), ("desk chair", "desk"),
])
func headNounMatchingDoesNotMatchAModifierOrAnEarlierWord(label: String, nonConcept: String) {
    // None of these may resolve to the concept named by their non-head word: a TV stand is not a
    // TV, a chest freezer is not a dresser, a desk chair is not a desk (it should resolve to
    // "chair" instead, since that word is its actual head noun).
    #expect(QuoteInventoryMatcher.concept(for: label) != QuoteInventoryMatcher.concept(for: nonConcept))
}

@Test func deskChairResolvesToChairNotDesk() {
    #expect(QuoteInventoryMatcher.concept(for: "desk chair") == QuoteInventoryMatcher.concept(for: "Chair"))
}

@Test(arguments: [
    ("65 inch TV", "tv"), ("large sectional sofa", "sofa"), ("queen box spring", "bed"),
])
func headNounMatchingStillResolvesCorrectlyThroughModifiers(label: String, expectedConcept: String) {
    #expect(QuoteInventoryMatcher.concept(for: label) == expectedConcept)
}

// --- matchInventory: synonyms, quantities, boxes, empty inventory -------------------------------

@Test func matchedItemUsesTheSynonymTable() {
    let quote = [quoteItem("Sofa")]
    let result = QuoteInventoryMatcher.matchInventory(household: [householdItem("Sectional")], quote: quote, verifiedFactPaths: allVerified(quote))
    #expect(result.matched.count == 1)
    #expect(result.matched.first?.label == "Sectional")
    #expect(result.missing.isEmpty)
    #expect(result.extra.isEmpty)
}

@Test func householdItemMissingFromTheQuoteIsReported() {
    let quote = [quoteItem("Desk")]
    let result = QuoteInventoryMatcher.matchInventory(household: [householdItem("Sectional")], quote: quote, verifiedFactPaths: allVerified(quote))
    #expect(result.missing.count == 1)
    #expect(result.missing.first?.label == "Sectional")
    #expect(result.missing.first?.quotedQuantity == 0)
    #expect(result.extra.count == 1)
    #expect(result.extra.first?.description == "Desk")
}

@Test func quantityShortfallIsMissingNotMatched() {
    let quote = [quoteItem("Nightstand", quantity: 1)]
    let result = QuoteInventoryMatcher.matchInventory(
        household: [householdItem("Nightstand", quantity: 2)], quote: quote, verifiedFactPaths: allVerified(quote),
    )
    #expect(result.matched.isEmpty)
    #expect(result.missing.count == 1)
    #expect(result.missing.first?.householdQuantity == 2)
    #expect(result.missing.first?.quotedQuantity == 1)
}

@Test func quoteCoveringAtLeastTheHouseholdQuantityIsMatched() {
    let quote = [quoteItem("Nightstand", quantity: 2)]
    let result = QuoteInventoryMatcher.matchInventory(
        household: [householdItem("Nightstand", quantity: 1)], quote: quote, verifiedFactPaths: allVerified(quote),
    )
    #expect(result.missing.isEmpty)
    #expect(result.matched.count == 1)
    #expect(result.matched.first?.householdQuantity == 1)
    #expect(result.matched.first?.quotedQuantity == 2)
}

@Test func unstatedQuoteQuantityDefaultsToOne() {
    let quote = [quoteItem("Desk", quantity: nil)]
    let result = QuoteInventoryMatcher.matchInventory(household: [householdItem("Desk", quantity: 1)], quote: quote, verifiedFactPaths: allVerified(quote))
    #expect(result.matched.first?.quotedQuantity == 1)
}

@Test func boxCountComparisonMatchesTheBriefsWorkedExample() {
    // docs/briefs/phase-1d-diff-and-risk.md deliverable 2: "18 boxes quoted, ~34 estimated".
    let household = [
        householdItem("Boxes - kitchen", category: .boxes, quantity: 20),
        householdItem("Boxes - books", category: .boxes, quantity: 14),
    ]
    let quote = [quoteItem("Boxes - books", quantity: 10), quoteItem("Boxes - misc", quantity: 8)]
    let result = QuoteInventoryMatcher.matchInventory(household: household, quote: quote, verifiedFactPaths: allVerified(quote))
    #expect(result.boxes.estimatedCount == 34)
    #expect(result.boxes.quotedCount == 18)
    #expect(result.boxes.isShortfallOverThreshold)
    // Boxes are reported only through `boxes`, never duplicated into matched/missing/extra.
    #expect(result.matched.isEmpty)
    #expect(result.missing.isEmpty)
    #expect(result.extra.isEmpty)
}

@Test func boxSpringOnTheQuoteIsNotCountedAsABox() {
    let household = [householdItem("Bed frame and box spring", quantity: 1)]
    let quote = [quoteItem("Box spring", quantity: 1)]
    let result = QuoteInventoryMatcher.matchInventory(household: household, quote: quote, verifiedFactPaths: allVerified(quote))
    #expect(result.matched.count == 1)
    #expect(result.boxes.quotedCount == 0)
}

@Test func emptyHouseholdInventoryPutsEveryQuoteItemInExtra() {
    let quote = [quoteItem("Piano"), quoteItem("Treadmill")]
    let result = QuoteInventoryMatcher.matchInventory(household: [], quote: quote, verifiedFactPaths: allVerified(quote))
    #expect(result.matched.isEmpty)
    #expect(result.missing.isEmpty)
    #expect(result.extra.count == 2)
    #expect(result.boxes.estimatedCount == 0)
    #expect(result.boxes.quotedCount == 0)
}

@Test func emptyQuoteInventoryPutsEveryHouseholdItemInMissing() {
    let result = QuoteInventoryMatcher.matchInventory(household: [householdItem("Sofa"), householdItem("Desk")], quote: [], verifiedFactPaths: [])
    #expect(result.matched.isEmpty)
    #expect(result.missing.count == 2)
    #expect(result.missing.allSatisfy { $0.quotedQuantity == 0 })
    #expect(result.extra.isEmpty)
}

@Test func bothInventoriesEmptyProducesAnEmptyResult() {
    let result = QuoteInventoryMatcher.matchInventory(household: [], quote: [], verifiedFactPaths: [])
    #expect(result.matched.isEmpty)
    #expect(result.missing.isEmpty)
    #expect(result.extra.isEmpty)
    #expect(result.boxes.estimatedCount == 0)
    #expect(result.boxes.quotedCount == 0)
    #expect(!result.boxes.isShortfallOverThreshold)
}

@Test func weightRangeIsCarriedThroughOnMatchedAndMissingEntries() {
    let quote = [quoteItem("Television")]
    let result = QuoteInventoryMatcher.matchInventory(
        household: [householdItem("TV", weightLb: (80, 120))], quote: quote, verifiedFactPaths: allVerified(quote),
    )
    #expect(result.matched.first?.weightRange?.lowLb == 80)
    #expect(result.matched.first?.weightRange?.highLb == 120)
}

// --- matchInventory: verification gates every quote entry (fix round 1, item 3) -----------------

@Test func unverifiedQuoteEntryDoesNotCountTowardMatchingMissingOrExtra() {
    let household = [householdItem("Sectional")]
    let quote = [quoteItem("Sofa")]  // would otherwise match the Sectional
    let result = QuoteInventoryMatcher.matchInventory(household: household, quote: quote, verifiedFactPaths: [])  // unverified
    // Dropped before any comparison: not matched, not counted as extra either - simply absent.
    #expect(result.matched.isEmpty)
    #expect(result.missing.count == 1)
    #expect(result.missing.first?.quotedQuantity == 0)
    #expect(result.extra.isEmpty)
}

@Test func unverifiedBoxEntryDoesNotCountTowardTheBoxTotal() {
    let household = [householdItem("Boxes", category: .boxes, quantity: 20)]
    let quote = [quoteItem("Boxes", quantity: 18)]
    let result = QuoteInventoryMatcher.matchInventory(household: household, quote: quote, verifiedFactPaths: [])  // unverified
    #expect(result.boxes.quotedCount == 0)
    #expect(result.boxes.isShortfallOverThreshold)
}

@Test(arguments: [
    (["inventory[0]"], 1),  // only the first of two entries verified
    (["inventory[0]", "inventory[1]"], 2),  // both verified
    ([], 0),  // neither verified
])
func onlyVerifiedQuoteEntriesCountTowardMatching(verifiedPaths: [String], expectedMatchedCount: Int) {
    let household = [householdItem("Sofa"), householdItem("Desk")]
    let quote = [quoteItem("Sofa"), quoteItem("Desk")]
    let result = QuoteInventoryMatcher.matchInventory(household: household, quote: quote, verifiedFactPaths: Set(verifiedPaths))
    #expect(result.matched.count == expectedMatchedCount)
    #expect(result.missing.count == 2 - expectedMatchedCount)
}
