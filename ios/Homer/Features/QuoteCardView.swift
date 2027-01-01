import HomerContracts
import HomerDomain
import SwiftUI

/// "Quote card: vendor with a carrier or broker badge, quote type, total, pickup and delivery
/// windows, valuation, deposit, cancellation. Every fact is tappable... Unverified facts carry a
/// 'Check this' badge. The inconsistency card appears when it applies." (docs/briefs/
/// phase-1b-ios-quote-flow.md). Domain words (Carrier, Broker, Binding estimate, Released/Full
/// Value Protection, Delivery window (spread)) match docs/glossary.md exactly.
struct QuoteCardView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize
    let document: DocumentProjection
    private let analysis: QuoteAnalysis?
    private let inventoryEvidence: InventoryEvidence?
    private let proposal: Proposal?
    private let assessment: RegistryAssessment
    private let figures: QuoteFigures
    private let schedule: QuoteSchedule
    private let review: QuoteReview?
    private let sumNote: String?

    init(document: DocumentProjection, board: MoveBoard, app: AppEnvironment) {
        let now = Date()
        self.document = document
        let current = board.currentQuote(document.id, now: now)
        analysis = current?.analysis
        inventoryEvidence = current?.evidence
        assessment = RegistryAssessment(route: board.route, document: document, now: now)
        let review = app.reading(for: document)
        self.review = review
        schedule = review?.schedule ?? document.quoteSchedule
        proposal = review?.proposal
        let entries = review?.figures ?? document.figures
        figures = entries
        sumNote = current.flatMap { entries.sumNote(for:$0.effective.extraction) }
    }

    @State private var sheetFactPath: String?
    @State private var selectedFigure: QuoteFigure?
    @State private var checkingList = false
    @State private var checkingMover = false
    @State private var selectedCount: InventorySourceRow?
    @State private var showingCostMethodPopover = false
    /// docs/briefs/phase-2c-questions-to-send.md: "'Questions to send' on the quote card".
    @State private var isShowingQuestionsToSend = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if document.kind == .quote, let extraction = document.quoteExtraction {
                header(extraction)
                registrationBadgeRow
                Divider()
                factRows(extraction)
                lineItemsSection
                if let costRange = analysis?.costRange {
                    Divider()
                    costRangeRow(costRange)
                }
                Divider()
                inventoryDifferencesSection
                if let flags = analysis?.flags, !flags.isEmpty {
                    Divider()
                    riskFlagsSection(flags)
                }
                if let notes = analysis?.checkNotes.filter({ $0.note != figures.breakdownNote }), !notes.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Still to check").font(.subheadline.weight(.semibold))
                        ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                            Text(note.note).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                        }
                    }
                }
                if Self.hasQuestionsToSend(analysis) {
                    Divider()
                    questionsToSendButton
                }
                if !document.messages.isEmpty {
                    Divider()
                    messagesSection
                }
            } else if let kind = document.kind, kind != .quote {
                // Deliverable 2 ("low-confidence classification"): the user answered "What is
                // this document?" with something other than "Moving quote" - stored, never
                // extracted.
                classifiedNonQuoteState(kind)
            } else if !environment.onlineTools.canRetry(document.id) {
                Label("Saved for local review", systemImage: "doc")
            } else if needsClassificationQuestion {
                classificationQuestionCard
            } else if environment.documentNeedsManualRetry(documentId: document.id) {
                // Fix round 1 item 5: every automatic processing attempt has been used - a
                // manual retry can still help (unlike quarantine, which never offers one).
                manualRetryState
            } else {
                readingState
            }
            Divider()
            // Works in every state of the card, because it reads the saved
            // original again and not the terms Homer already found.
            Button { checkingMover = true } label: {
                Label("Have Homer check this mover", systemImage: "doc.text.magnifyingglass")
                    .font(.headline).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .accessibilityIdentifier("quote.check-mover")
        }
        .homerSurface()
        .openCover(isPresented: $checkingMover) { MoverCheckView(spanish: false, document: document) }
        .openSheet(item: $sheetFactPath) { factPath in
            QuoteSourceSheetView(documentId: document.id, factPath: factPath, displayTitle: Self.title(for: factPath),
                                 expectedReview: QuoteStop(rawValue: factPath) == nil ? nil : review)
        }
        .openSheet(item: $selectedFigure) { row in
            QuoteSourceSheetView(documentId: document.id, factPath: row.id, displayTitle: row.title,
                                 expectedFigure: row, expectedReview: review)
        }
        .openSheet(isPresented: $checkingList) {
            QuoteSourceSheetView(documentId: document.id, factPath: "lineItems", displayTitle: "Charges and credits",
                                 expectedReview: review)
        }
        .openSheet(item: $selectedCount) { row in
            QuoteSourceSheetView(documentId: document.id, factPath: row.id, displayTitle: "Count on the quote", expectedCount: row)
        }
        .openSheet(isPresented: $isShowingQuestionsToSend) {
            QuestionsToSendSheetView(documentId: document.id, moveId: document.moveId)
        }
        .task {
            #if DEBUG
            // No UI automation in this environment to tap a fact row open by hand - see the same
            // note on RootView's other `--homer-screenshot-*` flags.
            let arguments = ProcessInfo.processInfo.arguments
            if (
                arguments.contains("--homer-screenshot-quote-source") || arguments.contains("--homer-screenshot-document-downloading")
                    // Fix round 1 items M1/L3 (security review): "Couldn't open this document."
                    || arguments.contains("--homer-screenshot-document-could-not-open")
            ),
                document.quoteExtraction != nil
            {
                sheetFactPath = "total"
            }
            // Deliverable 1 ("unverified quote line items"): opens the source sheet for whichever
            // line item still needs review, so its Confirm/Edit/"Not on this quote" controls are
            // screenshottable too, not just the card's own "Check this" badge.
            if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-line-item-source") {
                selectedFigure = figures.charges.first { $0.needsReview }
            }
            if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-questions-to-send"), Self.hasQuestionsToSend(analysis) {
                isShowingQuestionsToSend = true
            }
            #endif
        }
    }

    private var readingState: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Reading your quote\u{2026}")
                .foregroundStyle(HomerTheme.secondaryInk)
        }
        .padding(.vertical, 4)
    }

    /// Fix round 1 item 5's visible state: every automatic processing attempt is spent, but the
    /// document itself ingested fine, so a manual retry can still help.
    private var manualRetryState: some View {
        HStack(spacing: 10) {
            Text("Couldn't read this quote")
                .foregroundStyle(HomerTheme.secondaryInk)
            Spacer()
            Button("Retry") {
                Task { await environment.retryProcessing(documentId: document.id) }
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 4)
    }

    // --- low-confidence classification (docs/briefs/testflight-review-flows.md deliverable 2) -

    /// `classify_document` already ran and didn't produce a confident "quote" - the document is
    /// waiting on the user's own answer, not on another automatic attempt
    /// (`HouseholdStore.documentIdsNeedingProcessing`'s own doc comment covers why it never
    /// resumes this state either).
    private var needsClassificationQuestion: Bool {
        document.kind == nil && environment.proposal(documentId: document.id, task: "classify_document") != nil
    }

    private var classificationQuestionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What is this document?")
                .font(.subheadline.weight(.semibold))
            Text("Homer couldn’t identify the document from the first pages. Choose how to use it.")
                .font(.caption)
                .foregroundStyle(HomerTheme.secondaryInk)
            VStack(spacing: 8) {
                classificationAnswerButton(title: "Moving quote", kind: .quote)
                classificationAnswerButton(title: "Contract or bill of lading", kind: .billOfLading)
                classificationAnswerButton(title: "Rental or container reservation", kind: .rentalReservation)
                classificationAnswerButton(title: "Labor booking", kind: .laborBooking)
                classificationAnswerButton(title: "Something else", kind: .other)
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 4)
    }

    private func classificationAnswerButton(title: String, kind: DocumentKind) -> some View {
        Button {
            Task { try? await environment.answerDocumentClassification(documentId: document.id, kind: kind) }
        } label: {
            Text(title)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .accessibilityLabel("This document is \(title.lowercased())")
    }

    /// "Choosing contract stores it with no extraction yet (Phase 3)" / "choosing something else
    /// keeps the document and stops processing" (deliverable 2) - both just show what Homer
    /// saved this as, since there is nothing more to do with either yet.
    private func classifiedNonQuoteState(_ kind: DocumentKind) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "doc.text")
                .foregroundStyle(HomerTheme.secondaryInk)
            VStack(alignment: .leading, spacing: 2) {
                Text("Saved document")
                    .font(.subheadline)
                Text("Classified as \(Self.nonQuoteKindLabel(kind)). Review the original before relying on any terms.")
                    .font(.caption)
                    .foregroundStyle(HomerTheme.secondaryInk)
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }

    private static func nonQuoteKindLabel(_ kind: DocumentKind) -> String {
        switch kind {
        case .billOfLading, .orderForService: "a contract or bill of lading"
        case .rentalReservation: "a rental or container reservation"
        case .laborBooking: "a labor booking"
        case .other: "something else"
        default: kind.rawValue.replacingOccurrences(of: "_", with: " ")
        }
    }

    /// Fix round 1 item 12: vendor name and quote type are tappable facts too, through
    /// `factRow` - previously plain `Text`, with no "Check this" badge or source sheet even
    /// though both are facts `QuoteSpanVerification` already checks. `vendor.role` gets its own
    /// row (previously only a badge with no tap target of its own) rather than being folded into
    /// vendor.name's row - necessary now that item A1 makes it *always* a review item in v1, so
    /// it needs its own "Check this" independent of whether the name itself verified.
    ///
    /// Fix round 1 (structural lead decision): every row's displayed value and review state -
    /// `vendor.role`/`quoteType` included - now comes from `QuoteFactRowState.compute`
    /// (`rowState(for:in:)`), not from reading `document.confirmedFacts` and the committed
    /// extraction directly in this view. Previously `vendor.role`/`quoteType` fell back to the
    /// committed extraction's own (possibly forced-to-`.unknown`) value instead of the model's
    /// unverified suggestion, so a genuinely-verified "binding" quote type showed "Quote type
    /// unknown" with no indication of what to confirm.
    private func header(_ extraction: QuoteExtraction) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            let nameState = rowState(for: "vendor.name", in: extraction)
            factRow(
                factPath: "vendor.name", label: "Vendor", value: nameState.displayValue.isEmpty ? "Unknown vendor" : nameState.displayValue,
                needsReview: nameState.needsReview,
            )

            let roleState = rowState(for: "vendor.role", in: extraction)
            factRow(factPath: "vendor.role", label: "Role", value: roleLabel(roleState.displayValue), needsReview: roleState.needsReview)

            let quoteTypeState = rowState(for: "quoteType", in: extraction)
            factRow(factPath: "quoteType", label: "Quote type", value: quoteTypeLabel(quoteTypeState.displayValue), needsReview: quoteTypeState.needsReview)
        }
    }

    /// `QuoteFactRowState`'s displayed value for `factPath`, folding in this document's own
    /// `confirmedFacts` and `extract_quote` Proposal.
    private func rowState(for factPath: String, in extraction: QuoteExtraction) -> QuoteFactRowState.Row {
        QuoteFactRowState.compute(
            factPath: factPath, extraction: extraction, reviewCandidate: reviewCandidate(for: factPath), confirmedFacts: document.confirmedFacts,
        )
    }

    /// Labels take the raw rawValue text `QuoteFactRowState`/`CommitPolicy.displayValue` produce
    /// (for example "carrier"), not a typed enum directly - the same row state is also what a
    /// confirmed/corrected value is stored as (docs/briefs/phase-1d-wiring.md deliverable 1).
    private func roleLabel(_ raw: String) -> String {
        switch VendorRole(rawValue: raw) {
        case .carrier: return "Carrier"
        case .broker: return "Broker"
        default: return "Not stated"
        }
    }

    private func quoteTypeLabel(_ raw: String) -> String {
        switch QuoteType(rawValue: raw) {
        case .binding: return "Binding estimate"
        case .nonbinding: return "Non-binding estimate"
        case .bindingNotToExceed: return "Binding not-to-exceed"
        case .hourly: return "Hourly rate"
        default: return "Quote type unknown"
        }
    }

    /// "Every fact renders, verified or 'Check this', never silently omitted" (docs/briefs/
    /// phase-1d-wiring.md deliverable 3) - a row now shows whenever the fact is either committed
    /// *or* still a pending review item (`shouldShowFact`), not only when `extraction.<field>` is
    /// non-nil. Before this, an unverified optional fact was downgraded to `nil` by `CommitPolicy`
    /// and its row simply never appeared at all, with no "Check this" indication either - the
    /// inconsistency demo's missing Total row was this bug (a mismatched total fails its value
    /// check and so never verifies, downgrading `extraction.total` to `nil`).
    @ViewBuilder
    private func factRows(_ extraction: QuoteExtraction) -> some View {
        if let note = figures.pageReviewNotice {
            Label(note, systemImage: "doc.text.magnifyingglass")
                .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("quote.pages.check")
        }
        ForEach(figures.fields) { row in
            figureRow(row)
        }
        ForEach(schedule.rows) { row in
            factRow(
                factPath: row.id, label: row.state == .recorded ? row.stop.label + " · household entry" : row.stop.title,
                value: row.state == .absent ? "Add a date from the original" : row.label,
                needsReview: row.needsReview)
                .accessibilityIdentifier("quote.stop." + row.id)
        }
        let valuationState = rowState(for: "valuation", in: extraction)
        factRow(factPath: "valuation", label: "Valuation", value: valuationLabel(valuationState.displayValue), needsReview: valuationState.needsReview)

        let cancellationState = rowState(for: "cancellationTerms", in: extraction)
        if shouldShowFact("cancellationTerms", committedValue: extraction.cancellationTerms != nil, state: cancellationState) {
            factRow(factPath: "cancellationTerms", label: "Cancellation", value: cancellationState.displayValue, needsReview: cancellationState.needsReview)
        }
    }

    @ViewBuilder
    private var lineItemsSection: some View {
        if !figures.charges.isEmpty || figures.breakdownNote != nil || figures.addition != nil {
            Divider()
            VStack(alignment:.leading,spacing:HomerTheme.Space.small) {
                Text("Charges and credits").font(.headline).accessibilityAddTraits(.isHeader)
                if let note = figures.breakdownNote {
                    Label(note,systemImage:"text.magnifyingglass")
                        .font(.subheadline).foregroundStyle(HomerTheme.warning)
                }
                if figures.charges.count > 6 {
                    let open = figures.charges.filter(\.needsReview)
                    let other = figures.charges.filter { !$0.needsReview }
                    ForEach(open) { row in figureRow(row) }
                    if !other.isEmpty {
                        DisclosureGroup("Reviewed lines (\(other.count))") {
                            ForEach(other) { row in figureRow(row) }
                        }
                        .frame(minHeight:44)
                    }
                } else {
                    ForEach(figures.charges) { row in figureRow(row) }
                }
                if let addition = figures.addition {
                    Button { selectedFigure = addition } label: {
                        Label("Add a missing charge or credit", systemImage: "plus")
                            .multilineTextAlignment(.leading).frame(minHeight:44)
                    }
                    .accessibilityIdentifier("quote.figure.add")
                }
                if figures.canCheckList {
                    Button { checkingList = true } label: {
                        Label("Check the complete list",systemImage:"checklist").frame(minHeight:44)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("quote.list.open")
                }
                if let sumNote {
                    Text(verbatim:sumNote).font(.subheadline).monospacedDigit()
                        .accessibilityIdentifier("quote.figure.sum")
                }
            }
        }
    }

    private func figureRow(_ row: QuoteFigure) -> some View {
        Button { selectedFigure = row } label: {
            HStack(alignment:.center,spacing:12) {
                VStack(alignment:.leading,spacing:4) {
                    Text(row.title).font(.caption.weight(.medium)).foregroundStyle(HomerTheme.secondaryInk)
                    if let value = row.presentedValue {
                        Text(verbatim:value).monospacedDigit()
                            .font(row.id == "total" ? HomerTheme.heading : .body)
                        if row.state == .recorded {
                            Text(row.caption).font(.caption).foregroundStyle(HomerTheme.secondaryInk)
                        }
                    } else if row.needsReview {
                        Label(row.caption,systemImage:"exclamationmark.circle")
                            .font(.body.weight(.medium)).foregroundStyle(HomerTheme.warning)
                    } else {
                        Text(row.caption).foregroundStyle(HomerTheme.secondaryInk)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth:.infinity,alignment:.leading)
                Image(systemName:row.state == .absent ? "plus" : "chevron.right")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk).accessibilityHidden(true)
            }
            .frame(minHeight:48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children:.combine)
        .accessibilityHint("Open the source and review this entry.")
        .accessibilityIdentifier("quote.figure.\(row.isCharge ? row.title : row.id)")
    }

    /// A fact-bearing row shows if it has a committed value, or if it's still a pending ("Check
    /// this") review item - only a fact the model never asserted at all (no committed value *and*
    /// no review candidate - the document genuinely doesn't state it) is omitted.
    private func shouldShowFact(_ factPath: String, committedValue: Bool, state: QuoteFactRowState.Row) -> Bool {
        committedValue || !state.displayValue.isEmpty
    }

    // --- registration badge (docs/briefs/phase-1d-diff-and-risk.md deliverable 5) --------------

    private var registrationBadgeRow: some View {
        return Label(assessment.text, systemImage: assessment.needsReview ? "magnifyingglass" : "building.2")
            .font(.subheadline)
            .foregroundStyle(assessment.needsReview ? HomerTheme.warning : HomerTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    // --- realistic cost range (docs/briefs/phase-1d-diff-and-risk.md deliverable 4) ------------

    private func costRangeRow(_ costRange: QuoteAnalysisCostRange) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Planning scenario")
                    .font(.caption)
                    .foregroundStyle(HomerTheme.secondaryInk)
                Text("\(CommitPolicy.formatMoney(costRange.low)) \u{2013} \(CommitPolicy.formatMoney(costRange.high))")
                    .font(.body)
            }
            Spacer()
            Button {
                showingCostMethodPopover = true
            } label: {
                Image(systemName: "info.circle")
                    .foregroundStyle(HomerTheme.secondaryInk)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("How Homer estimated this range")
            .frame(minWidth: 44, minHeight: 44)
            .popover(isPresented: $showingCostMethodPopover) {
                Text(QuoteCostEstimator.planningExplanation(costRange))
                    .font(.footnote)
                    .padding()
                    .frame(minWidth: 240, idealWidth: 280)
                    .presentationCompactAdaptation(.popover)
            }
        }
    }

    // --- differences from your inventory (docs/briefs/phase-1d-diff-and-risk.md deliverable 2) -

    @ViewBuilder
    private var inventoryDifferencesSection: some View {
        if let comparison = analysis?.inventoryComparison {
            VStack(alignment: .leading, spacing: 6) {
                Text(comparison.heading)
                    .font(.subheadline.weight(.semibold))
                let changes = comparison.differences
                ForEach(Array(changes.prefix(3).enumerated()), id: \.offset) { _, line in
                    Text(line).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
                if changes.count > 3 {
                    DisclosureGroup("See \(changes.count - 3) more") {
                        ForEach(Array(changes.dropFirst(3).enumerated()), id: \.offset) { _, line in
                            Text(line).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                if comparison.quotedBoxCount == comparison.estimatedBoxCount, comparison.estimatedBoxCount > 0 {
                    Text("Both lists show \(comparison.estimatedBoxCount) boxes.")
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
                Text("Names can match common plurals. A packed carton counts once. Check unmatched lines with the mover.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
        } else if analysis?.checkNotes.contains(where: { $0.rule == .inventoryGaps }) != true {
            Text("Add a list or scan a room to compare quantities.")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }
        if let rows = inventoryEvidence, !rows.rows.isEmpty {
            DisclosureGroup("See \(rows.rows.count) printed \(rows.rows.count == 1 ? "count" : "counts")") {
                Text(rows.explanation).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                ForEach(rows.rows) { row in
                    Button {
                        selectedCount = row
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(row.title)
                            Label("Page \(row.span.page)", systemImage: "doc.text").font(.footnote)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .accessibilityHint("Review the original page and count")
                }
            }
        }
    }

    // --- risk flags (docs/briefs/phase-1d-diff-and-risk.md deliverable 3) -----------------------

    private func riskFlagsSection(_ flags: [QuoteAnalysisFlag]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Risk flags")
                .font(.subheadline.weight(.semibold))
            ForEach(Array(flags.enumerated()), id: \.offset) { _, flag in
                riskFlagRow(flag)
            }
        }
    }

    /// Tappable to its source fact when the flag rests on one (a plain quote fact path - not a
    /// "vendorRegistration."- or "inventoryMatch."-prefixed marker, neither of which has a span
    /// to show); otherwise plain text - the FMCSA registration and the inventory comparison as a
    /// whole have no single fact to open a source sheet for (the inventory section above is
    /// already the "source" for the latter).
    @ViewBuilder
    private func riskFlagRow(_ flag: QuoteAnalysisFlag) -> some View {
        if let factPath = flag.sourceFactPaths.first(where: { !$0.hasPrefix("vendorRegistration.") && !$0.hasPrefix("inventoryMatch.") }) {
            Button {
                sheetFactPath = factPath
            } label: {
                riskFlagLabel(flag)
            }
            .buttonStyle(.plain)
        } else {
            riskFlagLabel(flag)
        }
    }

    private func riskFlagLabel(_ flag: QuoteAnalysisFlag) -> some View {
        Label(flag.explanation, systemImage: Self.riskIcon(for: flag.severity))
            .font(.footnote)
            .foregroundStyle(Self.riskColor(for: flag.severity))
    }

    private static func riskIcon(for severity: QuoteAnalysisFlagSeverity) -> String {
        switch severity {
        case .critical: "exclamationmark.octagon.fill"
        case .high: "exclamationmark.triangle.fill"
        default: "exclamationmark.circle.fill"
        }
    }

    private static func riskColor(for severity: QuoteAnalysisFlagSeverity) -> Color {
        switch severity {
        case .critical: HomerTheme.danger
        case .high: HomerTheme.warning
        default: HomerTheme.warning
        }
    }

    // --- "Questions to send this mover" (docs/briefs/phase-2c-questions-to-send.md) -----------

    /// Only shows once there's actually something to ask - a flag or a check note
    /// (`MessageDraftBuilder` would otherwise draft an email with a greeting and a close and no
    /// questions at all, which isn't what this button is for).
    fileprivate static func hasQuestionsToSend(_ analysis: QuoteAnalysis?) -> Bool {
        guard let analysis else { return false }
        return !analysis.flags.isEmpty || !analysis.checkNotes.isEmpty
    }

    private var questionsToSendButton: some View {
        Button {
            isShowingQuestionsToSend = true
        } label: {
            Label("Questions to send", systemImage: "envelope")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
    }

    // --- negotiation history (docs/briefs/phase-2c-questions-to-send.md) -----------------------

    /// "The quote card shows 'Messages', listing drafts and sent messages with dates" - oldest
    /// first, the same order `DocumentProjection.messages` already keeps.
    private var messagesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Messages")
                .font(.subheadline.weight(.semibold))
            ForEach(document.messages) { message in
                messageRow(message)
            }
        }
    }

    private func messageRow(_ message: MessageProjection) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: message.sentAt != nil ? "checkmark.circle.fill" : "doc.text")
                .foregroundStyle(message.sentAt != nil ? HomerTheme.accent : HomerTheme.secondaryInk)
            VStack(alignment: .leading, spacing: 2) {
                Text(message.subject)
                    .font(.footnote.weight(.semibold))
                Text(Self.messageStatusLine(message))
                    .font(.caption)
                    .foregroundStyle(HomerTheme.secondaryInk)
                if message.userEdited {
                    Text("You edited this before sending. Your Mail app has the full text.")
                        .font(.caption)
                        .foregroundStyle(HomerTheme.secondaryInk)
                }
            }
            Spacer()
        }
        .accessibilityElement(children: .combine)
    }

    private static func messageStatusLine(_ message: MessageProjection) -> String {
        if let sentAt = message.sentAt {
            return "Sent \(Self.dateFormatter.string(from: sentAt))"
        }
        return "Drafted \(Self.dateFormatter.string(from: message.draftedAt))"
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    private func valuationLabel(_ raw: String) -> String {
        switch ValuationType(rawValue: raw) {
        case .releasedValue: return "Released Value Protection"
        case .fullValue: return "Full Value Protection"
        case .other: return "Other valuation"
        default: return "Valuation unknown"
        }
    }

    /// `needsReview` comes from `QuoteFactRowState.Row.needsReview` (`rowState(for:in:)`) - the
    /// single, tested source for whether the badge shows, not a second, separate check here.
    private func factRow(factPath: String, label: String, value: String, needsReview: Bool) -> some View {
        Button {
            sheetFactPath = factPath
        } label: {
            let stack = typeSize.isAccessibilitySize && needsReview
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(alignment: .top))
            stack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.caption)
                        .foregroundStyle(HomerTheme.secondaryInk)
                    Text(value)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                }
                if !typeSize.isAccessibilitySize || !needsReview { Spacer() }
                if needsReview {
                    checkThisBadge
                } else {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var checkThisBadge: some View {
        Label("Check this", systemImage: "exclamationmark.circle.fill")
            .font(.caption.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(HomerTheme.warning)
    }

    // --- review state (Proposal) ---------------------------------------------------------------

    private func reviewCandidate(for factPath: String) -> Proposal.Candidate? {
        proposal?.candidates.first { $0.factPath == factPath }
    }

    /// Counts and amounts carry their own source and reading identity.
    /// These remaining fields can be resolved by name.
    static func span(for factPath: String, in extraction: QuoteExtraction?) -> HomerContracts.Span? {
        guard let extraction else { return nil }
        switch factPath {
        case "vendor.name": return extraction.vendor.name?.span
        // Fix round 1 item 12: vendor.role and quoteType are now tappable factRows too, so
        // their source sheet needs a span case here (previously neither had one - vendor.role
        // was only a non-tappable badge, quoteType plain, non-tappable text).
        case "vendor.role": return extraction.vendor.role.span
        case "quoteType": return extraction.quoteType.span
        case "total": return extraction.total?.span
        case "pickupWindow": return extraction.pickupWindow?.span
        case "deliveryWindow": return extraction.deliveryWindow?.span
        case "valuation": return extraction.valuation.span
        case "deposit": return extraction.deposit?.span
        case "cancellationTerms": return extraction.cancellationTerms?.span
        default: return nil
        }
    }

    /// A review candidate's own cited `quote`/`page` (`Proposal.Candidate`), reconstructed as a
    /// `Span` - the fallback `span(for:in:)` above uses for any fact whose committed span is gone
    /// (every forced-review categorical fact, and any dropped line item). `nil` whenever the
    /// candidate itself has no citation, same as `span(for:in:)`'s own `nil` cases.
    static func syntheticSpan(from candidate: Proposal.Candidate?) -> HomerContracts.Span? {
        guard let candidate, let quote = candidate.quote, let page = candidate.page else { return nil }
        return HomerContracts.Span(page: page, quote: quote)
    }

    /// Not `private`: see `span(for:in:)`'s own note - `QuoteComparisonView` reuses this for the
    /// same small set of fact paths.
    static func title(for factPath: String) -> String {
        if factPath.hasPrefix("lineItems[") { return "Line item" }
        switch factPath {
        case "vendor.name": return "Vendor"
        // Fix round 1 item 12: vendor.role/quoteType's own cases, for the same reason as
        // span(for:) above.
        case "vendor.role": return "Role"
        case "quoteType": return "Quote type"
        case "total": return "Total"
        case "pickupWindow": return "Pickup window"
        case "deliveryWindow": return "Delivery window"
        case "valuation": return "Valuation"
        case "deposit": return "Deposit"
        case "estimatedWeightLb": return "Estimated weight"
        case "estimatedVolumeCuFt": return "Estimated volume"
        case "cancellationTerms": return "Cancellation"
        default: return "Source"
        }
    }
}

extension String: @retroactive Identifiable {
    public var id: String { self }
}
