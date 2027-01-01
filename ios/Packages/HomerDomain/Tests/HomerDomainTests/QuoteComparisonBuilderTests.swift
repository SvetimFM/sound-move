import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

// docs/briefs/phase-2a-compare-quotes.md exit criteria: every row's derivation, every state,
// ordering, inventory match with and without inventory (and with missing volumes - true of every
// scenario here, since QuoteAnalysisInventoryCount never carries one), a broker detected from
// FMCSA vs from a confirmed role, a quote not yet analyzed, and two quotes from the same mover.

// MARK: - Fixtures

private func comparisonInput(
    documentId: UUID = UUID(), extraction: QuoteExtraction? = nil, confirmedFacts: [String: String] = [:],
    reviewCandidates: [Proposal.Candidate] = [], vendorRegistration: VendorRegistration? = nil, analysis: QuoteAnalysis? = nil,
) -> QuoteComparisonInput {
    QuoteComparisonInput(
        documentId: documentId, extraction: extraction, confirmedFacts: confirmedFacts,
        reviewCandidates: reviewCandidates, vendorRegistration: vendorRegistration, analysis: analysis,
    )
}

private func costRange(lowCents: Int, highCents: Int, method: String = "binding_plus_10pct") -> QuoteAnalysisCostRange {
    QuoteAnalysisCostRange(low: Money(amountCents: lowCents, currency: "USD"), high: Money(amountCents: highCents, currency: "USD"), confidence: 0.8, method: method)
}

private func analysis(
    inventoryComparison: QuoteAnalysisInventoryComparison? = nil, flags: [QuoteAnalysisFlag] = [], costRange: QuoteAnalysisCostRange? = nil,
) -> QuoteAnalysis {
    QuoteAnalysis(inventoryComparison: inventoryComparison, flags: flags, checkNotes: [], costRange: costRange)
}

private func flag(severity: QuoteAnalysisFlagSeverity, rule: QuoteAnalysisRiskRule = .nonbindingQuote) -> QuoteAnalysisFlag {
    QuoteAnalysisFlag(rule: rule, severity: severity, explanation: "test flag", sourceFactPaths: [])
}

private func inventoryCount(_ label: String, householdQuantity: Int, quotedQuantity: Int) -> QuoteAnalysisInventoryCount {
    QuoteAnalysisInventoryCount(label: label, category: .furniture, householdQuantity: householdQuantity, quotedQuantity: quotedQuantity)
}

// MARK: - A quote with nothing extracted yet ("Still reading")

@Test func noExtractionMeansEveryRowStillReading() {
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: nil)]).columns[0]

    for row in QuoteComparisonRowKind.allCases {
        let cell = column.cell(for: row)
        #expect(cell.state == .stillReading)
        #expect(cell.value == "")
    }
    #expect(column.expectedFinalMidpointCents == nil)
}

// MARK: - A quote extracted but not yet analyzed ("Still reading" only for analysis-backed rows)

@Test func quoteNotYetAnalyzedStillReadsFactRowsButAnalysisRowsStillRead() {
    let quote = makeQuote(vendorRole: .broker, quoteType: .nonbinding, totalCents: 300000, valuation: .releasedValue)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: nil)]).columns[0]

    // Fact-backed rows don't need `analysis` at all - they read straight off the extraction.
    #expect(column.cell(for: .mover).state == .verified)
    #expect(column.cell(for: .quotedTotal).state == .verified)
    #expect(column.cell(for: .quoteType).value == "Nonbinding")
    #expect(column.cell(for: .valuation).value == "Released Value Protection")
    #expect(column.cell(for: .custody).value == "Broker")

    // Everything `quote.analyzed` would carry isn't there yet.
    #expect(column.cell(for: .expectedFinal).state == .stillReading)
    #expect(column.cell(for: .inventoryMatch).state == .stillReading)
    #expect(column.cell(for: .risk).state == .stillReading)
    #expect(column.expectedFinalMidpointCents == nil)
}

// MARK: - Mover / quoted total: plain fact rows, every state

@Test func moverIsVerifiedWhenCommitted() {
    let quote = makeQuote(totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote)]).columns[0]
    let cell = column.cell(for: .mover)
    #expect(cell.value == "Acme Movers")
    #expect(cell.state == .verified)
    #expect(cell.detail == .factPath("vendor.name"))
}

@Test func quotedTotalIsNotStatedWhenTheQuoteNamesNoTotal() {
    let quote = makeQuote(totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote)]).columns[0]
    let cell = column.cell(for: .quotedTotal)
    #expect(cell.value == "")
    #expect(cell.state == .notStated)
}

@Test func quotedTotalIsCheckThisWhenOnlyAnUnverifiedSuggestionExists() {
    // The model asserted a total but its span didn't verify - CommitPolicy drops it from the
    // committed extraction entirely, leaving only the review candidate.
    let quote = makeQuote(totalCents: nil)
    let candidate = Proposal.Candidate(factPath: "total", displayValue: "$2,450.00", verified: false, reason: "span did not verify")
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, reviewCandidates: [candidate])]).columns[0]
    let cell = column.cell(for: .quotedTotal)
    #expect(cell.value == "$2,450.00")
    #expect(cell.state == .checkThis)
}

// MARK: - Quote type: labels and the "nonbinding" emphasis

@Test func quoteTypeLabelsEveryKnownValue() {
    for (type, label) in [(QuoteType.binding, "Binding"), (.bindingNotToExceed, "Not-to-exceed"), (.nonbinding, "Nonbinding"), (.hourly, "Hourly")] {
        let quote = makeQuote(quoteType: type, totalCents: nil)
        let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote)]).columns[0]
        #expect(column.cell(for: .quoteType).value == label)
    }
}

@Test func nonbindingQuoteTypeIsEmphasized() {
    let quote = makeQuote(quoteType: .nonbinding, totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote)]).columns[0]
    #expect(column.cell(for: .quoteType).isEmphasized == true)
}

@Test func bindingQuoteTypeIsNotEmphasized() {
    let quote = makeQuote(quoteType: .binding, totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote)]).columns[0]
    #expect(column.cell(for: .quoteType).isEmphasized == false)
}

@Test func quoteTypeIsCheckThisForAGenuinelyBindingUnconfirmedSuggestion() {
    // Binding is a "favorable" value (CommitPolicy.isFavorableValueRequiringForcedReview) -
    // forced to review regardless of verification, so the committed extraction carries .unknown
    // until confirmed, with only a review candidate to say what the model actually saw.
    let quote = makeQuote(quoteType: .unknown, totalCents: nil)
    let candidate = Proposal.Candidate(factPath: "quoteType", displayValue: "binding", verified: false, reason: "always review")
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, reviewCandidates: [candidate])]).columns[0]
    let cell = column.cell(for: .quoteType)
    #expect(cell.value == "Binding")
    #expect(cell.state == .checkThis)
}

@Test func quoteTypeIsNotStatedWhenNeverAsserted() {
    let quote = makeQuote(quoteType: .unknown, totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote)]).columns[0]
    #expect(column.cell(for: .quoteType).state == .notStated)
    #expect(column.cell(for: .quoteType).value == "")
}

// MARK: - Valuation

@Test func valuationLabelsReleasedAndFullValue() {
    let released = makeQuote(totalCents: nil, valuation: .releasedValue)
    // Full value is the favorable/forced-review counterpart (CommitPolicy.
    // isFavorableValueRequiringForcedReview) - the committed extraction carries .unknown until
    // confirmed, same shape as the quoteType case above.
    let full = makeQuote(totalCents: nil, valuation: .unknown)
    let fullCandidate = Proposal.Candidate(factPath: "valuation", displayValue: "full_value", verified: false, reason: "always review")

    let releasedColumn = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: released)]).columns[0]
    let fullColumn = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: full, reviewCandidates: [fullCandidate])]).columns[0]

    #expect(releasedColumn.cell(for: .valuation).value == "Released Value Protection")
    #expect(releasedColumn.cell(for: .valuation).state == .checkThis)
    let verifiedColumn = QuoteComparisonBuilder.build(quotes: [
        comparisonInput(extraction: released, confirmedFacts: ["valuation": "released_value"]),
    ]).columns[0]
    #expect(verifiedColumn.cell(for: .valuation).state == .verified)
    // Full value is the favorable/forced-review counterpart - real suggested value, "Check this".
    #expect(fullColumn.cell(for: .valuation).value == "Full Value Protection")
    #expect(fullColumn.cell(for: .valuation).state == .checkThis)
}

// MARK: - Who has your stuff: FMCSA vs a confirmed role vs unknown

@Test func aRoleConflictIsDatedAndCannotSilentlyReplaceTheQuote() throws {
    let registration = registration()
    let quote = makeQuote(vendorRole: .broker, totalCents: 120_000)
    let column = QuoteComparisonBuilder.build(quotes: [
        comparisonInput(extraction: quote, vendorRegistration: registration)
    ]).columns[0]
    let cell = column.cell(for: .custody)
    #expect(cell.value == "Roles differ" && cell.state == .checkThis)
    guard case .derived(let reason) = cell.detail else { Issue.record("Expected a dated explanation"); return }
    #expect(reason.contains(registration.savedDate) && reason.contains("differs"))
}

@Test func custodyIsCarrierFromFMCSA() {
    let quote = makeQuote(vendorRole: .unknown, totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, vendorRegistration: registration())]).columns[0]
    let cell = column.cell(for: .custody)
    #expect(cell.value == "Carrier")
    #expect(cell.state == .verified)
    #expect(cell.isEmphasized == false)
}

@Test func custodyIsBrokerFromFMCSA() {
    let brokerRegistration = registration(authorities: [
        VendorRegistrationAuthority(kind: .carrierCommon, status: .none),
        VendorRegistrationAuthority(kind: .carrierContract, status: .none),
        VendorRegistrationAuthority(kind: .broker, status: .active),
    ])
    let quote = makeQuote(vendorRole: .unknown, totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, vendorRegistration: brokerRegistration)]).columns[0]
    let cell = column.cell(for: .custody)
    #expect(cell.value == "Broker")
    #expect(cell.state == .verified)
    #expect(cell.isEmphasized == true)
}

@Test func custodyIsCarrierFromAConfirmedRoleWithNoFMCSALookupYet() {
    // "carrier" is the favorable value CommitPolicy always forces to review - the committed
    // extraction carries .unknown until the user confirms it (confirmedFacts), independent of
    // whether FMCSA has ever been looked up (vendorRegistration stays nil here).
    let quote = makeQuote(vendorRole: .unknown, totalCents: nil)
    let column = QuoteComparisonBuilder.build(
        quotes: [comparisonInput(extraction: quote, confirmedFacts: ["vendor.role": "carrier"], vendorRegistration: nil)],
    ).columns[0]
    let cell = column.cell(for: .custody)
    #expect(cell.value == "Carrier")
    #expect(cell.state == .verified)
}

@Test func custodyIsBrokerFromAConfirmedRoleWithNoFMCSALookupYet() {
    // The user corrected or confirmed the role as broker (review of PR #30: the brief's "broker
    // detected from FMCSA vs from a confirmed role" needs the confirmed-broker case too).
    let quote = makeQuote(vendorRole: .unknown, totalCents: nil)
    let column = QuoteComparisonBuilder.build(
        quotes: [comparisonInput(extraction: quote, confirmedFacts: ["vendor.role": "broker"], vendorRegistration: nil)],
    ).columns[0]
    let cell = column.cell(for: .custody)
    #expect(cell.value == "Broker")
    #expect(cell.state == .verified)
    #expect(cell.isEmphasized == true)
}

@Test func custodyIsBrokerFromAVerifiedUnfavorableRoleWithNoFMCSALookup() {
    // "broker" is not a favorable value, so a genuinely span-verified one commits for real.
    let quote = makeQuote(vendorRole: .broker, totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, vendorRegistration: nil)]).columns[0]
    let cell = column.cell(for: .custody)
    #expect(cell.value == "Broker")
    #expect(cell.state == .verified)
    #expect(cell.isEmphasized == true)
}

@Test func custodyIsUnknownAndCheckThisWhenNothingResolvesIt() {
    let quote = makeQuote(vendorRole: .unknown, totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, vendorRegistration: nil)]).columns[0]
    let cell = column.cell(for: .custody)
    #expect(cell.value == "Unknown")
    #expect(cell.state == .checkThis)
}

@Test func custodyFallsThroughToVendorRoleWhenFMCSACannotResolveIt() {
    // Both authority kinds active: QuoteAnalysisWiring.resolveVendorRole can't pick one, so this
    // falls through to the quote's own (here, confirmed) vendor.role fact instead of guessing.
    let bothActive = registration(authorities: [
        VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
        VendorRegistrationAuthority(kind: .carrierContract, status: .none),
        VendorRegistrationAuthority(kind: .broker, status: .active),
    ])
    let quote = makeQuote(vendorRole: .unknown, totalCents: nil)
    let column = QuoteComparisonBuilder.build(
        quotes: [comparisonInput(extraction: quote, confirmedFacts: ["vendor.role": "carrier"], vendorRegistration: bothActive)],
    ).columns[0]
    #expect(column.cell(for: .custody).value == "Carrier")
}

// MARK: - Our expected final: states, formatting, and "far above the quote" emphasis

@Test func expectedFinalIsNotStatedWhenTheQuoteHasNoTotal() {
    let analysisWithNoRange = analysis(costRange: nil)
    let quote = makeQuote(totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: analysisWithNoRange)]).columns[0]
    #expect(column.cell(for: .expectedFinal).state == .notStated)
    #expect(column.expectedFinalMidpointCents == nil)
}

@Test func expectedFinalShowsTheRangeAndMethodAndIsEmphasizedWhenFarAboveTheQuote() {
    let quote = makeQuote(totalCents: 389_000)
    // Midpoint $7,000 vs a $3,890 quote - more than 15% above, so it's emphasized (brief: "the
    // $3,890 quote stops looking cheap").
    let range = costRange(lowCents: 580_000, highCents: 820_000, method: "nonbinding_volume_ratio")
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: analysis(costRange: range))]).columns[0]
    let cell = column.cell(for: .expectedFinal)
    #expect(cell.value == "$5,800.00 \u{2013} $8,200.00")
    #expect(cell.state == .verified)
    #expect(cell.isEmphasized == true)
    guard case .derived(let explanation) = cell.detail else {
        Issue.record("expected a derived explanation")
        return
    }
    #expect(explanation.contains("nonbinding"))
    #expect(column.expectedFinalMidpointCents == 700_000)
}

@Test func expectedFinalIsNotEmphasizedWhenCloseToTheQuote() {
    let quote = makeQuote(totalCents: 500_000)
    let range = costRange(lowCents: 500_000, highCents: 550_000) // midpoint $5,250 - 5% above.
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: analysis(costRange: range))]).columns[0]
    #expect(column.cell(for: .expectedFinal).isEmphasized == false)
}

// MARK: - Inventory match: with inventory, without inventory, a low match, and a defensive zero

@Test func inventoryMatchIsNoInventoryYetWhenTheHouseholdHasNoItems() {
    let quote = makeQuote(totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: analysis(inventoryComparison: nil))]).columns[0]
    let cell = column.cell(for: .inventoryMatch)
    #expect(cell.value == "No inventory yet")
    #expect(cell.state == .notStated)
    #expect(cell.isEmphasized == false)
}

@Test func inventoryMatchComputesAPercentFromMatchedAndMissingQuantitiesAndBoxes() {
    // Every QuoteAnalysisInventoryCount this comparison carries has no volume field at all
    // (schemas/common/QuoteAnalysisInventoryCount.schema.json) - this is the brief's own
    // documented fallback ("matched items over inventory items when volumes are missing"),
    // exercised here with volumes missing by construction, not by choice.
    let comparison = QuoteAnalysisInventoryComparison(
        matched: [inventoryCount("Sofa", householdQuantity: 4, quotedQuantity: 4)],
        missing: [], extra: [], quotedBoxCount: 18, estimatedBoxCount: 20,
    )
    let quote = makeQuote(totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: analysis(inventoryComparison: comparison))]).columns[0]
    let cell = column.cell(for: .inventoryMatch)
    // (4 matched + min(18, 20) boxes) / (4 matched + 0 missing + 20 estimated boxes) = 22/24.
    #expect(cell.value == "92% match")
    // Two boxes still need checking even when the ratio is high.
    #expect(cell.state == .checkThis)
    #expect(cell.isEmphasized)
}

@Test func inventoryMatchIsEmphasizedWhenLow() {
    let comparison = QuoteAnalysisInventoryComparison(
        matched: [], missing: [inventoryCount("Desk", householdQuantity: 2, quotedQuantity: 0)], extra: [], quotedBoxCount: 0, estimatedBoxCount: 6,
    )
    let quote = makeQuote(totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: analysis(inventoryComparison: comparison))]).columns[0]
    let cell = column.cell(for: .inventoryMatch)
    #expect(cell.value == "0% match")
    #expect(cell.isEmphasized == true)
}

@Test func inventoryMatchIsNoInventoryYetWhenEveryQuantityIsZero() {
    let comparison = QuoteAnalysisInventoryComparison(matched: [], missing: [], extra: [], quotedBoxCount: 0, estimatedBoxCount: 0)
    let quote = makeQuote(totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: analysis(inventoryComparison: comparison))]).columns[0]
    #expect(column.cell(for: .inventoryMatch).value == "No inventory yet")
}

/// Fix round 1 (finding 2): "check QuoteComparisonBuilder's inventory-match row... it reads
/// quote.analyzed, so it should follow automatically; confirm it with a test" - runs the real
/// `QuoteAnalysisWiring.computeAnalysis` (not a hand-built `QuoteAnalysisInventoryComparison`) for
/// the same item once moving and once set aside, so this proves the row follows the *real*
/// disposition-filtering pipeline end to end, not just this builder's own direct inputs.
@Test func inventoryMatchFollowsADispositionChangeThroughTheRealAnalysisPipeline() {
    let quote = makeQuote(totalCents: nil, inventory: [quoteItem("Sofa")])
    let effectiveExtraction = EffectiveQuoteExtraction(extraction: quote, verifiedFactPaths: allVerified(quote.inventory))

    let movingSofa = householdItemProjection("Sofa", disposition: .move)
    let movingAnalysis = QuoteAnalysisWiring.computeAnalysis(
        effectiveExtraction: effectiveExtraction, vendorRegistration: nil, householdItems: QuoteAnalysisWiring.movingHouseholdItemSummaries([movingSofa]),
    )
    let movingColumn = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: movingAnalysis)]).columns[0]
    #expect(movingColumn.cell(for: .inventoryMatch).value == "100% match")

    let setAsideSofa = householdItemProjection("Sofa", disposition: .donate)
    let setAsideAnalysis = QuoteAnalysisWiring.computeAnalysis(
        effectiveExtraction: effectiveExtraction, vendorRegistration: nil, householdItems: QuoteAnalysisWiring.movingHouseholdItemSummaries([setAsideSofa]),
    )
    let setAsideColumn = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: setAsideAnalysis)]).columns[0]
    #expect(setAsideColumn.cell(for: .inventoryMatch).value == "No inventory yet")
}

// MARK: - Risk: the documented severity rollup

@Test func absenceOfFlagsIsNotAnAssessmentOfSafety() {
    let quote = makeQuote(totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: analysis(flags: []))]).columns[0]
    #expect(column.cell(for: .risk).value == "No flags")
    #expect(column.cell(for: .risk).state == .verified)
    guard case .derived(let text) = column.cell(for: .risk).detail else {
        Issue.record("Explain what the comparison has not checked")
        return
    }
    #expect(text.contains("independently") && text.contains("carry"))
}

@Test func aFlagWithAnUnfamiliarSeverityStillCallsForReview() throws {
    let other = try JSONDecoder().decode(QuoteAnalysisFlagSeverity.self, from: Data(#""future_severity""#.utf8))
    let unknown = QuoteAnalysisFlag(
        rule: .highDeposit, severity: other, explanation: "Check when the deposit is due.", sourceFactPaths: ["deposit"])
    let another = QuoteAnalysisFlag(
        rule: .inventoryGaps, severity: other, explanation: "Check the box count.", sourceFactPaths: ["inventory"])
    let quote = makeQuote(totalCents: 125_000)
    let rows: [([QuoteAnalysisFlag], String)] = [
        ([unknown], "Review"),
        ([another, unknown], "Review"),
        ([another, flag(severity: .high), unknown, flag(severity: .medium)], "High"),
        ([unknown, flag(severity: .medium)], "Medium"),
        ([flag(severity: .high), unknown], "High"),
        ([unknown, flag(severity: .critical)], "High"),
    ]
    for (flags, expected) in rows {
        let input = comparisonInput(extraction: quote, analysis: analysis(flags: flags))
        let cell = QuoteComparisonBuilder.build(quotes: [input]).columns[0].cell(for: .risk)
        #expect(cell.value == expected)
        #expect(cell.state == .checkThis)
        guard case .derived(let text) = cell.detail else {
            Issue.record("The warning must remain available for review")
            continue
        }
        for warning in flags { #expect(text.contains(warning.explanation)) }
        let prompt = flags.contains(another) ? "Check these warnings separately." : "Check this warning separately."
        #expect(text.contains(prompt))
        #expect(!text.contains("future_severity") && !text.contains("0 of"))
    }
}

@Test func riskIsMediumWithOnlyMediumFlags() {
    let quote = makeQuote(totalCents: nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: analysis(flags: [flag(severity: .medium)]))]).columns[0]
    #expect(column.cell(for: .risk).value == "Medium")
}

@Test func riskIsHighWithAnyHighOrCriticalFlag() {
    let quote = makeQuote(totalCents: nil)
    let highColumn = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: analysis(flags: [flag(severity: .medium), flag(severity: .high)]))]).columns[0]
    let criticalColumn = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote, analysis: analysis(flags: [flag(severity: .critical)]))]).columns[0]
    #expect(highColumn.cell(for: .risk).value == "High")
    #expect(criticalColumn.cell(for: .risk).value == "High")
}

// MARK: - Ordering: by the expected-final midpoint, not the quoted price

@Test func ordersColumnsByExpectedFinalMidpointNotQuotedPrice() {
    let quoted524k = UUID()
    let quoted475k = UUID()
    let quoted389k = UUID()

    func input(_ id: UUID, quotedCents: Int, midLow: Int, midHigh: Int) -> QuoteComparisonInput {
        comparisonInput(documentId: id, extraction: makeQuote(totalCents: quotedCents), analysis: analysis(costRange: costRange(lowCents: midLow, highCents: midHigh)))
    }

    let quotes = [
        input(quoted524k, quotedCents: 524_000, midLow: 500_000, midHigh: 600_000), // mid 550,000 - lowest
        input(quoted475k, quotedCents: 475_000, midLow: 600_000, midHigh: 700_000), // mid 650,000 - highest
        input(quoted389k, quotedCents: 389_000, midLow: 550_000, midHigh: 600_000), // mid 575,000 - middle
    ]

    let ordered = QuoteComparisonBuilder.build(quotes: quotes).columns.map(\.documentId)

    // Quoted-price order would be [389k, 475k, 524k]; input order is [524k, 475k, 389k]. Neither
    // matches - only midpoint order does.
    #expect(ordered == [quoted524k, quoted389k, quoted475k])
}

@Test func columnsWithNoExpectedFinalSortLastAndKeepTheirRelativeOrder() {
    let withRange = UUID()
    let firstWithoutRange = UUID()
    let secondWithoutRange = UUID()

    let quotes = [
        comparisonInput(documentId: firstWithoutRange, extraction: makeQuote(totalCents: nil), analysis: analysis(costRange: nil)),
        comparisonInput(documentId: withRange, extraction: makeQuote(totalCents: 100_000), analysis: analysis(costRange: costRange(lowCents: 100_000, highCents: 110_000))),
        comparisonInput(documentId: secondWithoutRange, extraction: nil),
    ]

    let ordered = QuoteComparisonBuilder.build(quotes: quotes).columns.map(\.documentId)
    #expect(ordered == [withRange, firstWithoutRange, secondWithoutRange])
}

// MARK: - Two quotes from the same mover

@Test func twoQuotesFromTheSameMoverStayAsSeparateColumns() {
    let firstId = UUID()
    let secondId = UUID()
    let quotes = [
        comparisonInput(documentId: firstId, extraction: makeQuote(totalCents: 300_000), analysis: analysis(costRange: costRange(lowCents: 300_000, highCents: 330_000))),
        comparisonInput(documentId: secondId, extraction: makeQuote(totalCents: 250_000), analysis: analysis(costRange: costRange(lowCents: 260_000, highCents: 280_000))),
    ]

    let comparison = QuoteComparisonBuilder.build(quotes: quotes)

    #expect(comparison.columns.count == 2)
    for column in comparison.columns {
        #expect(column.cell(for: .mover).value == "Acme Movers")
    }
    // Still ordered by their own (distinct) midpoints, not collapsed together.
    #expect(comparison.columns.map(\.documentId) == [secondId, firstId])
}


@Test func syncedWithoutProposalAndClearedEntriesCanStillBeReviewedFromTheComparison() {
    for entry in [nil, "unknown", "bad"] as [String?] {
        let quote = makeQuote(totalCents: 1000, valuation: .unknown)
        let input = comparisonInput(extraction: quote, confirmedFacts: entry.map { ["valuation": $0] } ?? [:])
        let column = QuoteComparisonBuilder.build(quotes: [input]).columns[0]
        #expect(column.cell(for: .valuation).state == .checkThis)
        #expect(column.cell(for: .valuation).detail == .factPath("valuation"))
    }
}

@Test func countCoverageIncludesPartialMatchesAndNeverRoundsAwayALastMissingBox() {
    let quote = makeQuote(totalCents: 125_000)
    let scenarios: [(Int, Int, Int, String)] = [(4,0,0,"67% match"),(2,0,0,"33% match"),(0,998,999,"99% match")]
    for (quoted, boxes, expected, percentage) in scenarios {
        let comparison = QuoteAnalysisInventoryComparison(
            matched: [],
            missing: boxes == 0 ? [inventoryCount("Chair", householdQuantity: 6, quotedQuantity: quoted)] : [],
            extra: [], quotedBoxCount: boxes, estimatedBoxCount: expected)
        let column = QuoteComparisonBuilder.build(quotes: [
            comparisonInput(extraction: quote, analysis: analysis(inventoryComparison: comparison))
        ]).columns[0]
        #expect(column.cell(for: .inventoryMatch).value == percentage)
    }
}

@Test func openQuestionsAreVisibleInTheTableWithoutAPositiveSafetyRating() {
    let quote = makeQuote(totalCents: 120_000)
    let review = QuoteAnalysis(inventoryComparison: nil, flags: [], checkNotes: [
        .init(rule:.inventoryGaps,factPaths:["inventory"],note:"Check the box list."),
        .init(rule:.releasedValueProtection,factPaths:["valuation"],note:"Check the selection.")
    ],costRange:nil)
    let column = QuoteComparisonBuilder.build(quotes: [comparisonInput(extraction: quote,analysis: review)]).columns[0]
    #expect(column.cell(for: .risk).value == "Review")
    #expect(column.cell(for: .risk).state == .checkThis)
    #expect(column.cell(for: .inventoryMatch).value == "Check counts")
    #expect(column.cell(for: .inventoryMatch).state == .checkThis)
}
