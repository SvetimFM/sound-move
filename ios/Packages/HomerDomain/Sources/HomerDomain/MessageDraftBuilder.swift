import Foundation
import HomerContracts

/// One question offered in the "Questions to send this mover" sheet (docs/briefs/
/// phase-2c-questions-to-send.md, journey stage 6: "one tap drafts a short email from the
/// structured facts"). `id` is stable across a rebuild of the same draft (it never includes
/// anything positional like an array index into `flags`/`checkNotes`, which `questions(flags:
/// checkNotes:)`'s own dedup/sort would otherwise reorder) - a `message.drafted` event's
/// `questionIds` records exactly these ids, so `MessageDraftContent.body(selectedQuestionIds:)`
/// can always tell which questions a past draft kept ticked.
public struct MessageQuestion: Identifiable, Hashable, Sendable {
    public let id: String
    public let rule: QuoteRiskRule
    public let severity: QuoteRiskSeverity
    /// Phrased as a question to send *to the mover*, never an instruction to the user and never
    /// an accusation (CLAUDE.md invariant 9; docs/glossary.md "plain words").
    public let text: String

    public init(id: String, rule: QuoteRiskRule, severity: QuoteRiskSeverity, text: String) {
        self.id = id
        self.rule = rule
        self.severity = severity
        self.text = text
    }
}

/// A drafted "Questions to send this mover" email: a deterministic template over already-
/// committed facts, never a model call (brief: "No new AI task: drafts are deterministic
/// templates over committed facts"). `MessageDraftBuilder.draft` is the only producer.
public struct MessageDraftContent: Hashable, Sendable {
    /// The name used in this draft. Omit apparent contact details and
    /// keep only the redacted value, including in the saved history.
    public let vendorName: String?
    public let subject: String
    public let greeting: String
    public let moveLine: String
    /// Every candidate question, deduplicated and ordered by severity - the user unticks any of
    /// these before sending (`body(selectedQuestionIds:)`), never adds one of their own; adding
    /// free text is `QuoteSourceSheetView`-style editing, out of this phase's scope.
    public let questions: [MessageQuestion]
    public let close: String
    /// Pre-filled only from a stated, verified fact (brief: "The mover's email address is pre-
    /// filled when the quote states one... Otherwise the To field is left empty"). `nil` today in
    /// every real case: `QuoteExtraction` has no vendor-email fact yet (see this type's call site
    /// for why) - kept as a real field, not hardcoded away, so a future phase that adds one needs
    /// no change here.
    public let recipientEmail: String?

    public init(vendorName: String?, subject: String, greeting: String, moveLine: String, questions: [MessageQuestion], close: String, recipientEmail: String?) {
        self.vendorName = vendorName
        self.subject = subject
        self.greeting = greeting
        self.moveLine = moveLine
        self.questions = questions
        self.close = close
        self.recipientEmail = recipientEmail
    }

    /// The email body a Mail compose sheet would show, built from only the ticked questions
    /// (`selectedQuestionIds`), in this draft's own order - unticking a question removes it from
    /// the body without changing the position of the ones that remain. Runs `ClassERedaction` on
    /// the result as defense in depth (docs/architecture/privacy-and-security.md: "a deterministic,
    /// best-effort redaction pass... as defense in depth"): nothing in this template ever carries
    /// class E content today, but this is the first place a drafted message actually leaves the
    /// device (through the user's own mail app), so the same belt-and-suspenders redaction the
    /// gateway path uses applies here too, for whatever reaches the body in a later phase.
    public func body(selectedQuestionIds: Set<String>) -> String {
        let selected = questions.filter { selectedQuestionIds.contains($0.id) }
        var lines = [greeting, "", moveLine]
        if !selected.isEmpty {
            lines.append("")
            for (index, question) in selected.enumerated() {
                lines.append("\(index + 1). \(question.text)")
            }
        }
        lines.append("")
        lines.append(close)
        return ClassERedaction.redactClassE(lines.joined(separator: "\n"))
    }

    /// The subject as it is logged and as Mail gets it: one finalized string, so the history always
    /// matches what was sent (review of PR #35).
    public var finalizedSubject: String {
        ClassERedaction.redactClassE(subject)
    }

    /// What `message.drafted` stores for this send. When the user edited the preview, the stored
    /// body is the template for the selected questions and `userEdited` is true: their own words
    /// go to Mail only, never into Homer's synced history, because redaction is pattern-based and
    /// could miss a code written in an unusual way.
    public func committedBody(selectedQuestionIds: Set<String>, editedText: String) -> (body: String, userEdited: Bool) {
        let template = body(selectedQuestionIds: selectedQuestionIds)
        let edited = editedText.trimmingCharacters(in: .whitespacesAndNewlines) != template.trimmingCharacters(in: .whitespacesAndNewlines)
        return (template, edited)
    }
}

/// The text the questions sheet commits and hands to Mail: the user's edited preview with class E
/// content (access codes) redacted. The preview is editable, so the template's own redaction isn't
/// enough; this runs on exactly what leaves the sheet (review of PR #35).
public struct FinalizedMessageBody: Hashable, Sendable {
    public let text: String
    /// True when redaction changed the user's text, so the sheet can say so.
    public let removedAccessCode: Bool

    public static func finalize(_ editedText: String) -> FinalizedMessageBody {
        let redacted = ClassERedaction.redactClassE(editedText)
        return FinalizedMessageBody(text: redacted, removedAccessCode: redacted != editedText)
    }
}

/// Builds a "Questions to send this mover" draft (docs/briefs/phase-2c-questions-to-send.md) from
/// a quote's effective extraction, its risk flags and check notes, the move and the household.
/// Pure and deterministic - no model call, no side effects; `AppEnvironment` is the only caller,
/// and `DocumentCommands.draftMessage` is what actually commits one.
public enum MessageDraftBuilder {
    /// - Parameters:
    ///   - extraction: The quote's effective extraction (`EffectiveQuoteExtraction.compute`),
    ///     already overlaid with any confirmed/corrected facts - the same input
    ///     `QuoteAnalysisWiring.computeAnalysis` takes, so the mover's name here always matches
    ///     what the quote card currently shows.
    ///   - flags, checkNotes: The quote's current risk assessment
    ///     (`QuoteAnalysisReverseMapper.riskFlags`/`checkNotes`, reconstructed from the committed
    ///     `QuoteAnalysis`) - one question template per flag rule and per check note (brief
    ///     deliverable).
    ///   - move: For the date window in the move-in-one-line sentence. Its `dateWindow` is
    ///     omitted from that sentence when `nil` (not yet set).
    ///   - originAddress, destinationAddress: The move's two homes, read separately because
    ///     `MoveProjection` itself only carries home ids. Only `city`/`region` are ever used -
    ///     never `line1`/`line2`/`postalCode` (brief: "Excluded: street addresses... Recipients
    ///     see only cities").
    ///   - household: For the close's signoff, when the household has a name.
    ///   - documentReceivedAt: The quote document's own `receivedAt` - stands in for "the quote
    ///     number" in the move-in-one-line sentence (brief: "the quote number or date when
    ///     stated"). `QuoteExtraction` has no quote-number fact today, so this is always the
    ///     branch that fires; kept as its own named clause rather than silently dropped, so a
    ///     later phase that adds a quote-number fact can prefer it over the date with a small,
    ///     local change right here.
    public static func draft(
        extraction: EffectiveQuoteExtraction,
        flags: [QuoteRiskFlag],
        checkNotes: [QuoteRiskCheckNote],
        move: MoveProjection,
        originAddress: Address,
        destinationAddress: Address,
        household: HouseholdProjection,
        documentReceivedAt: Date,
    ) -> MessageDraftContent {
        let vendorName = (extraction.extraction.vendor.name?.value).flatMap { value -> String? in
            let text = ClassERedaction.redactClassE(value.trimmingCharacters(in: .whitespacesAndNewlines))
            return MoveTextPrivacy.publicField(text) ? text : nil
        }
        let hasVendorName = !(vendorName?.isEmpty ?? true)

        let subject = hasVendorName ? "Questions about your quote \u{2013} \(vendorName!)" : "Questions about your quote"
        let greeting = hasVendorName ? "Hi \(vendorName!)," : "Hello,"
        let moveLine = moveLine(move: move, originAddress: originAddress, destinationAddress: destinationAddress, documentReceivedAt: documentReceivedAt)
        let questions = questions(flags: flags, checkNotes: checkNotes)
        let close = close(household: household)

        return MessageDraftContent(
            vendorName: hasVendorName ? vendorName : nil, subject: subject, greeting: greeting, moveLine: moveLine,
            questions: questions, close: close, recipientEmail: nil,
        )
    }

    // MARK: - The move in one line

    private static func moveLine(move: MoveProjection, originAddress: Address, destinationAddress: Address, documentReceivedAt: Date) -> String {
        let origin = cityLabel(originAddress)
        let destination = cityLabel(destinationAddress)
        var line: String =
            switch (origin.isEmpty, destination.isEmpty) {
            case (false, false): "We're moving from \(origin) to \(destination)"
            case (false, true): "We're moving from \(origin)"
            case (true, false): "We're moving to \(destination)"
            case (true, true): "We're planning our move"
            }

        if let dateWindow = move.dateWindow {
            line += ", \(dateWindow.flexibility == .exact ? "on" : "around") \(HumanDateFormatting.humanDateRange(from: dateWindow.earliestOn, to: dateWindow.latestOn))"
        }

        // "the quote number or date when stated" - see this type's own doc comment on
        // `documentReceivedAt` for why this is always the date branch today.
        line += ", regarding the quote you sent us on \(humanDate(documentReceivedAt))."
        return line
    }

    /// "City, Region" - the same shape `ios/Homer/Support/Address+Placemark.swift`'s own
    /// `shortLabel` uses for the UI, reimplemented here rather than depended on: HomerDomain
    /// cannot import the app target (CLAUDE.md "No logic in the app target" - this is the logic,
    /// the app target only renders what it's given), and it is exactly this narrow, so there is
    /// nothing to share beyond the one line.
    private static func cityLabel(_ address: Address) -> String {
        guard address.country == "US" || address.country == "ZZ" else { return "" }
        let city = try? ReservationInput.city(address.city)
        let region = address.country == "US" ? MoveRoute.stateCode(address.region) : nil
        return [city, region].compactMap { $0 }.joined(separator: ", ")
    }

    /// A UTC calendar-day reading of an instant, for display only - never round-tripped back into
    /// data (`HumanDateFormatting.humanDateRange(from:to:)` wants a `CalendarDate`, and
    /// `documentReceivedAt` is an instant, not one). Deliberately UTC, not the device's current
    /// time zone: this runs wherever `AppEnvironment` calls it, not necessarily in the home's own
    /// time zone, and a document's `receivedAt` is itself recorded in UTC
    /// (schemas/events/DocumentReceived.schema.json) - this is a human-readable label on an
    /// already-UTC instant, not a new source of truth about what day it was somewhere.
    private static func humanDate(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let calendarDate = CalendarDate(year: components.year ?? 1970, month: components.month ?? 1, day: components.day ?? 1)
        return HumanDateFormatting.humanDateRange(from: calendarDate, to: calendarDate)
    }

    // MARK: - The close

    private static func close(household: HouseholdProjection) -> String {
        guard let name = household.name, !name.isEmpty else { return "Thanks for your time." }
        return "Thanks for your time,\n\(name)"
    }

    // MARK: - Questions: one template per flag rule and per check note, deduplicated and ordered

    /// Flags first (in the risk table's own order, same as `QuoteRiskAssessor.assessQuoteRisk`),
    /// then check notes, so a rule that happens to produce byte-identical text from both sources
    /// keeps its flag-sourced phrasing (the more specific one) when `dedupedByText` drops the
    /// later duplicate. The combined, deduped list is then sorted by severity - stable, so ties
    /// keep this insertion order (the same "sorted is stable" reasoning `AttentionCardBuilder`
    /// already documents).
    private static func questions(flags: [QuoteRiskFlag], checkNotes: [QuoteRiskCheckNote]) -> [MessageQuestion] {
        var candidates: [MessageQuestion] = []
        for flag in flags {
            candidates += questionsForFlag(flag)
        }
        for note in checkNotes {
            candidates += questionsForCheckNote(note)
        }
        return dedupedByText(candidates).sorted { $0.severity < $1.severity }
    }

    private static func dedupedByText(_ candidates: [MessageQuestion]) -> [MessageQuestion] {
        var seenText = Set<String>()
        return candidates.filter { seenText.insert($0.text).inserted }
    }

    /// One to three questions per flagged rule, phrased for the mover (contrast
    /// `AttentionCardBuilder.actions(for:)`'s "Ask..." phrasing, which is advice to the *user*,
    /// not text to send).
    private static func questionsForFlag(_ flag: QuoteRiskFlag) -> [MessageQuestion] {
        let texts: [String] =
            switch flag.rule {
            case .vendorNotAuthorizedOrOutOfService:
                ["Could you tell us why FMCSA shows this status for your company?", "Could you provide a currently authorized USDOT or MC number?"]
            case .brokerOnly:
                ["Which carrier will actually be moving our belongings?", "Could you share that carrier's USDOT number?", "Who should we contact on moving day?"]
            case .nonbindingQuote:
                ["What could change the final weight or price on our move?", "Would you be able to offer a binding or not-to-exceed quote instead?"]
            case .releasedValueProtection:
                ["Where does my paperwork record the valuation choice?", "What are the limits, deductibles and price of each replacement option?"]
            case .inventoryGaps:
                inventoryGapsQuestionTexts(for: flag.source)
            case .highDeposit:
                ["What is the deposit non-refundable for?", "Could you walk us through the cancellation terms?"]
            case .lineItemsDontAddUp:
                ["Could you reconcile the line items with the stated total?"]
            case .noTotalStated:
                ["Could you provide a written total or a not-to-exceed price?"]
            case .identifierMismatch:
                ["Could you confirm your USDOT and MC numbers?"]
            }
        return texts.enumerated().map { index, text in MessageQuestion(id: "\(ruleKey(flag.rule))_\(index)", rule: flag.rule, severity: flag.severity, text: text) }
    }

    private static func inventoryGapsQuestionTexts(for source: QuoteRiskSource) -> [String] {
        let missingItemsQuestion = "Could you re-survey the items on our list and confirm the counts and any exclusions?"
        let boxCountQuestion = "Could you confirm the box count in writing?"
        guard case .inventoryMatch(let trigger) = source else { return [missingItemsQuestion, boxCountQuestion] }
        switch trigger {
        case .missingItems: return [missingItemsQuestion]
        case .boxShortfall: return [boxCountQuestion]
        case .both: return [missingItemsQuestion, boxCountQuestion]
        }
    }

    /// Ask without implying that a price differs when a value is still open.
    private static func questionsForCheckNote(_ note: QuoteRiskCheckNote) -> [MessageQuestion] {
        if note.rule == .inventoryGaps && note.factPaths.contains(where: { $0 == "estimatedVolumeCuFt" || $0 == "estimatedWeightLb" }) {
            return [.init(id: "shipment_units_check", rule: .inventoryGaps, severity: .high,
                text: "What shipment weight in pounds or volume in cubic feet did you use to calculate the price?")]
        }
        let text: String =
            switch note.rule {
            case .vendorNotAuthorizedOrOutOfService: "Could you confirm your company's current FMCSA operating status?"
            case .brokerOnly: "Are you the carrier for this move, or a broker?"
            case .nonbindingQuote: "Is this a binding or a nonbinding estimate?"
            case .releasedValueProtection: "Which valuation options are available, and where would I record the choice?"
            case .inventoryGaps: "Could you confirm the inventory list on this quote is complete?"
            case .highDeposit: "Could you confirm the deposit amount and the total?"
            case .lineItemsDontAddUp: "Could you confirm the line items and the total on this quote?"
            case .noTotalStated: "Could you provide a written total for this move?"
            case .identifierMismatch: "Could you confirm your USDOT and MC numbers match the same FMCSA registration?"
            }
        return [MessageQuestion(id: "\(ruleKey(note.rule))_check", rule: note.rule, severity: intrinsicSeverity(for: note.rule), text: text)]
    }

    /// Every rule's severity regardless of whether it manifested as a flag or a check note
    /// (mirrors the literal severities `QuoteRiskAssessor.assessQuoteRisk`'s own `append*Flag`
    /// functions use) - a check note alone carries no severity of its own
    /// (`QuoteRiskCheckNote` has no `severity` field), but it still needs one to rank against
    /// flag-sourced questions.
    private static func intrinsicSeverity(for rule: QuoteRiskRule) -> QuoteRiskSeverity {
        switch rule {
        case .vendorNotAuthorizedOrOutOfService: .critical
        case .brokerOnly, .inventoryGaps, .lineItemsDontAddUp, .identifierMismatch: .high
        case .nonbindingQuote, .releasedValueProtection, .highDeposit, .noTotalStated: .medium
        }
    }

    /// A stable, snake_case key per rule for question ids - mirrors
    /// `schemas/common/QuoteAnalysisRiskRule.schema.json`'s own enum values, so the two line up
    /// for anyone cross-referencing an event's `questionIds` against that schema.
    private static func ruleKey(_ rule: QuoteRiskRule) -> String {
        switch rule {
        case .vendorNotAuthorizedOrOutOfService: "vendor_not_authorized_or_out_of_service"
        case .brokerOnly: "broker_only"
        case .nonbindingQuote: "nonbinding_quote"
        case .releasedValueProtection: "released_value_protection"
        case .inventoryGaps: "inventory_gaps"
        case .highDeposit: "high_deposit"
        case .lineItemsDontAddUp: "line_items_dont_add_up"
        case .noTotalStated: "no_total_stated"
        case .identifierMismatch: "identifier_mismatch"
        }
    }
}
