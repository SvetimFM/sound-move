import Foundation
import HomerContracts

/// A person can inspect any competing reading, but a current value has to
/// come from the checked row or an explicit, parseable user decision.
public struct QuoteFigure: Identifiable, Equatable, Sendable {
    public enum State: String, Sendable {
        case checked, recorded, open, invalid, absent, removed
    }
    public let id: String
    public let title: String
    public let state: State
    public let displayValue: String
    public let original: String?
    public let quote: String?
    public let page: Int?
    public let reason: String?
    public let competing: [String]
    public let isCharge: Bool
    let candidate: Proposal.Candidate?
    let citationAgrees: Bool
    public var needsReview: Bool { state == .open || state == .invalid }
    public var usable: Bool { state == .checked || state == .recorded }
    public var canConfirm: Bool {
        state == .open && citationAgrees && !displayValue.isEmpty && displayValue != CommitPolicy.lineItemExcludedValue
            && CommitPolicy.normalizedCorrection(factPath: id, input: displayValue) != nil
    }
    public var entryHint: String {
        switch id {
        case "estimatedWeightLb": "Enter one positive weight in pounds, with up to three decimal places."
        case "estimatedVolumeCuFt": "Enter one positive volume in cubic feet, with up to three decimal places."
        case "total", "deposit": "Enter one USD amount from $0 to $9,999,999.99 with up to two decimal places."
        default: "Enter a short description and one USD amount. Choose Credit for a discount or refund."
        }
    }
}

/// Open line positions survive sync independently of a local proposal. Their
/// keys are scoped to the exact reading. A new extraction cannot attach an
/// earlier edit to a different line in the same position.
public struct QuoteFigures: Equatable, Sendable {
    public let fields: [QuoteFigure]
    public let charges: [QuoteFigure]
    public let breakdownNote: String?
    public let pageReviewNotice: String?
    public let addition: QuoteFigure?
    public let earlierDecisions: [String]
    public let canCheckList: Bool
    let resolved: [QuoteLineItem]
    public var pending: [QuoteFigure] { (fields + charges).filter(\.needsReview) }
    public func figure(_ path: String) -> QuoteFigure? {
        if path == QuoteFigureHistory.addKey { return addition }
        return fields.first { $0.id == path } ?? charges.first { $0.id == path }
    }

    private static func row(
        id: String, title: String, printed: String, span: Span?, evidence: Bool, checked: Bool, pending: Bool,
        candidate: Proposal.Candidate?, recorded: String?, answer: QuoteFigureHistory.Answer?
    ) -> QuoteFigure {
        let input = !printed.isEmpty ? printed : candidate?.displayValue
        let source = input.map(ClassERedaction.redactClassE)
        let isLine = id.hasPrefix("lineItems[")
        let state: QuoteFigure.State
        let display: String
        let reason: String?
        if let recorded {
            let value = CommitPolicy.normalizedCorrection(factPath: id, input: recorded)
            if value == CommitPolicy.lineItemExcludedValue {
                state = .removed
                display = CommitPolicy.lineItemExcludedValue
                reason = nil
            } else if let value {
                state = .recorded
                display = value
                reason = nil
            } else {
                state = .invalid
                display = ""
                if answer?.waiting == true {
                    reason =
                        "Part of this entry’s history is missing. Let the move sync or check the original and record your own answer."
                } else if (answer?.competing.count ?? 0) > 1 {
                    reason =
                        "The household recorded different answers. Check the original and decide which one applies."
                } else {
                    reason = "An earlier entry could not be read safely. Check the original and enter the value again."
                }
            }
        } else if evidence && checked {
            state = .checked
            display = printed
            reason = nil
        } else if pending || input != nil {
            state = .open
            display = source ?? ""
            if source?.isEmpty != false && isLine {
                reason =
                    "This proposed line was left open on another device. Compare the listed charges with the original and fill in a missing line, or leave this one out."
            } else if !printed.isEmpty {
                reason = "Check the original row. This reading has no matching check of the printed figure."
            } else {
                reason =
                    "Compare the complete line with the original. Check the sign, currency or unit and any other amounts."
            }
        } else {
            state = .absent
            display = ""
            reason = nil
        }
        return QuoteFigure(
            id: id, title: title, state: state, displayValue: display, original: source,
            quote: (span?.quote ?? candidate?.quote).map(ClassERedaction.redactClassE),
            page: span?.page ?? candidate?.page, reason: reason, competing: answer?.competing ?? [],
            isCharge: isLine, candidate: candidate, citationAgrees: evidence)
    }

    init(document: DocumentProjection, proposal: Proposal? = nil) {
        guard let raw = document.quoteExtraction else {
            fields = []
            charges = []
            resolved = []
            breakdownNote = nil
            pageReviewNotice = nil
            addition = nil
            earlierDecisions = []
            canCheckList = false
            return
        }
        let audit = document.figureAudit.flatMap { proof in
            (document.figureHistory.reading == nil || document.figureHistory.reading == proof.reading)
                && proof.isConsistent(with: raw) ? proof : nil
        }
        let checkedPages = audit?.covers(document.pageCount) == true
        let checkedPrices = checkedPages && audit?.checkedForCompetingPrices == true
        let candidates = proposal?.candidates.filter { !$0.verified } ?? []
        let history = document.figureHistory
        let answers = document.confirmedFacts
        let definitions: [(String, String, Span?)] = [
            ("total", "Total", raw.total?.span),
            ("deposit", "Deposit", raw.deposit?.span),
            ("estimatedWeightLb", "Estimated weight", raw.estimatedWeightLb?.span),
            ("estimatedVolumeCuFt", "Estimated volume", raw.estimatedVolumeCuFt?.span),
        ]
        fields = definitions.map { key, label, span in
            Self.row(
                id: key, title: label, printed: CommitPolicy.displayValue(forFactPath: key, in: raw), span: span,
                evidence: NumericCitation.supportsSaved(key, quote: raw, pageCount: document.pageCount),
                checked: key == "total" || key == "deposit" ? checkedPrices : checkedPages,
                pending: audit?.fields.contains(key) == true, candidate: candidates.first { $0.factPath == key },
                recorded: answers[key], answer: history.answer(key))
        }

        let maxRows = QuoteVerification.maximumLines
        let count = audit?.lineCount ?? min(maxRows, raw.lineItems.count)
        let waiting = Set(audit?.pending ?? [])
        let suggestions = candidates.filter { $0.factPath.hasPrefix("lineItems[") }
        var nextOpen = 0
        var nextStored = 0
        var lines: [QuoteFigure] = []
        var known: [QuoteLineItem] = []
        let reading = audit?.reading ?? history.reading
        let earlier = reading == nil ? CommitPolicy.lineItemFactPaths(for: Array(raw.lineItems.prefix(maxRows))) : []
        for position in 0..<count {
            let hint: Proposal.Candidate?
            let source: QuoteLineItem?
            let key: String
            if let reading {
                key = "lineItems[\(position)]@\(reading.uuidString)"
            } else {
                key = earlier[position] + ".original"
            }
            if waiting.contains(position) {
                hint = suggestions.count == waiting.count ? suggestions[nextOpen] : nil
                nextOpen += 1
                source = nil
            } else {
                hint = nil
                source = raw.lineItems[nextStored]
                nextStored += 1
            }
            let row = Self.row(
                id: key, title: "Line \(position+1)",
                printed: source.map { "\($0.description): \(CommitPolicy.formatMoney($0.amount))" } ?? "",
                span: source?.span,
                evidence: source.map { NumericCitation.supportsSaved($0, pageCount: document.pageCount) } == true,
                checked: checkedPrices,
                pending: waiting.contains(position), candidate: hint, recorded: answers[key],
                answer: history.answer(key))
            lines.append(row)
            if row.state == .checked, let source { known.append(source) }
            if row.state == .recorded, let item = Self.item(row) { known.append(item) }
        }
        var incompleteEarlierList = false
        if audit == nil {
            // Only older versions could record a line using a content digest.
            // An explicit whole-list review covers unseen, unsaved suggestions.
            let suffix = reading.map { "@\($0.uuidString)" } ?? ""
            let old = answers.keys.compactMap { id -> String? in
                guard id.hasPrefix("lineItems["), id.contains("]#"), !id.hasSuffix(".original") else { return nil }
                if !id.contains("@") { return id }
                guard !suffix.isEmpty, id.hasSuffix(suffix) else { return nil }
                return String(id.dropLast(suffix.count))
            }
            let keys = Set(old).union(history.listChecked ? [] : suggestions.map(\.factPath)).sorted()
            incompleteEarlierList = keys.count > maxRows - lines.count
            for base in keys.prefix(maxRows - lines.count) {
                let key = base + suffix
                let entry = answers[key] != nil ? key : base
                let row = Self.row(
                    id: key, title: "Earlier line \(lines.count+1)", printed: "", span: nil,
                    evidence: false, checked: false, pending: true,
                    candidate: suggestions.first { $0.factPath == base },
                    recorded: answers[entry], answer: history.answer(entry))
                lines.append(row)
                if row.state == .recorded, let item = Self.item(row) { known.append(item) }
            }
        }
        let additions = history.addedKeys
        for (n, key) in additions.prefix(maxRows * 2).enumerated() {
            let row = Self.row(
                id: key, title: "Added line \(n+1)", printed: "", span: nil,
                evidence: false, checked: false, pending: true, candidate: nil, recorded: answers[key],
                answer: history.answer(key))
            lines.append(row)
            if row.state == .recorded, let item = Self.item(row) { known.append(item) }
        }
        charges = lines
        if !checkedPages && (fields.contains(where: \.needsReview) || lines.contains(where: \.needsReview)) {
            if document.pageCount > QuotePageReview.pageLimit {
                pageReviewNotice =
                    "Homer checks images for prices and quantities in files up to \(QuotePageReview.pageLimit) pages. Compare all \(document.pageCount) pages and enter the figures you checked."
            } else {
                pageReviewNotice =
                    "Homer hasn’t checked every page image for competing figures. Compare the complete estimate before using a price or quantity."
            }
        } else if !checkedPrices
            && (lines.contains(where: \.needsReview)
                || fields.contains { ($0.id == "total" || $0.id == "deposit") && $0.needsReview })
        {
            pageReviewNotice =
                "This earlier reading used a narrower price check. Review each price against the full estimate, including changes and credits."
        } else {
            pageReviewNotice = nil
        }
        let active = lines.filter { $0.state != .removed }.count
        let unresolved = lines.filter(\.needsReview).count
        let tooMany =
            raw.lineItems.count > maxRows || incompleteEarlierList || active > maxRows || additions.count > maxRows * 2
        let prior = history.priorDifferences(from: known)
        earlierDecisions = prior
        let names = known.map { QuoteNumbers.serviceName($0.description) }
        let possibleOverlap = !additions.isEmpty && names.count != Set(names).count
        // An earlier, complete page check with zero proposed lines
        // contributes no automated charge to a household-only list.
        let earlierLines = !checkedPrices && (checkedPages ? count > 0 : !lines.isEmpty)
        let needsFullCheck =
            !history.listChecked && (earlierLines || !prior.isEmpty || possibleOverlap)
        let noRoom = history.lineBasis.count > QuoteFigureHistory.maximumBasis
        let incompleteHistory = history.missingLineHistory
        if incompleteHistory {
            breakdownNote =
                "A review on another phone includes entries that haven’t arrived. Let the move sync before using the sum."
        } else if tooMany || (needsFullCheck && noRoom) {
            breakdownNote =
                "This list exceeds the review limit. Check a separate itemization with the mover before using any sum."
        } else if unresolved > 0 {
            breakdownNote =
                unresolved == 1
                ? "Check one open charge or credit before adding the lines."
                : "Check \(unresolved) open charges or credits before adding the lines."
        } else if known.count != lines.filter(\.usable).count {
            breakdownNote = "Check each charge and credit against the original before using a line sum."
        } else if needsFullCheck {
            if possibleOverlap {
                breakdownNote =
                    "A service name appears more than once. Check each line against the original so you count it once."
            } else if !prior.isEmpty {
                breakdownNote =
                    "This reading differs from earlier household decisions. Check the complete list before using the sum."
            } else {
                breakdownNote =
                    "This reading has no complete charge list check. Compare all charges and credits with the written total."
            }
        } else {
            breakdownNote = nil
        }
        canCheckList =
            history.reading != nil && needsFullCheck && !incompleteHistory && !noRoom && !tooMany && unresolved == 0
            && known.count == lines.filter(\.usable).count
        if history.reading != nil && !tooMany && active < maxRows && additions.count < maxRows * 2 {
            addition = Self.row(
                id: QuoteFigureHistory.addKey, title: "Missing charge or credit",
                printed: "", span: nil, evidence: false, checked: false, pending: false, candidate: nil, recorded: nil,
                answer: nil)
        } else {
            addition = nil
        }
        resolved = breakdownNote == nil ? known : []
    }

    private static func item(_ row: QuoteFigure) -> QuoteLineItem? {
        guard let line = EffectiveQuoteExtraction.parseLineItem(row.displayValue) else { return nil }
        return .init(description: line.description, amount: line.amount, span: nil)
    }

    /// Keep the untouched model reading available to the source sheet. All
    /// current calculations, questions and offer prefill take this path instead.
    func effective(in document: DocumentProjection) -> EffectiveQuoteExtraction? {
        guard let raw = document.quoteExtraction else { return nil }
        let schedule = document.quoteSchedule
        var facts = document.confirmedFacts.filter { !CommitPolicy.isFigure($0.key) && QuoteStop(rawValue: $0.key) == nil }
        let confirmed = facts["valuation"].flatMap {
            CommitPolicy.normalizedCorrection(factPath: "valuation", input: $0)
        }
        facts["valuation"] = confirmed ?? "unknown"
        for field in fields {
            switch field.state {
            case .recorded: facts[field.id] = field.displayValue
            case .checked: break
            case .absent, .removed, .invalid, .open: facts[field.id] = CommitPolicy.lineItemExcludedValue
            }
        }
        let current = QuoteExtraction(
            vendor: raw.vendor, quoteType: raw.quoteType, total: raw.total, lineItems: resolved,
            includedServices: raw.includedServices, excludedServices: raw.excludedServices, inventory: raw.inventory,
            basis: raw.basis, estimatedWeightLb: raw.estimatedWeightLb, estimatedVolumeCuFt: raw.estimatedVolumeCuFt,
            valuation: raw.valuation, pickupWindow: schedule.pickup.checked, deliveryWindow: schedule.delivery.checked,
            deposit: raw.deposit, cancellationTerms: raw.cancellationTerms)
        let result = EffectiveQuoteExtraction.compute(
            extraction: current, confirmedFacts: facts,
            baseVerifiedFactPaths: CommitPolicy.verifiedFactPaths(in: current))
        if confirmed != nil { return result }
        return .init(
            extraction: result.extraction, verifiedFactPaths: result.verifiedFactPaths.subtracting(["valuation"]))
    }
}

extension DocumentProjection {
    public var figures: QuoteFigures { .init(document: self) }
}

extension QuoteReview {
    public var figures: QuoteFigures { .init(document: document, proposal: proposal) }
}

extension QuoteFigures {
    func row(for candidate: Proposal.Candidate) -> QuoteFigure? {
        let matches = (fields + charges).filter { $0.candidate == candidate }
        return matches.count == 1 ? matches.first : nil
    }
}

extension QuoteReview {
    func figureEvent(_ row: QuoteFigure, value: String?, context: CommandContext) throws -> EventEnvelope {
        let history = document.figureHistory
        let path = row.id == QuoteFigureHistory.addKey ? QuoteFigureHistory.added(context.commandId, readingID) : row.id
        let choice: String?
        if let value {
            guard value != CommitPolicy.lineItemExcludedValue else { throw MoveInputError.invalid }
            if ClassERedaction.redactClassE(value) != value { throw MoveInputError.access }
            guard let normalized = CommitPolicy.normalizedCorrection(factPath: path, input: value)
            else { throw MoveInputError.invalid }
            choice = normalized
        } else {
            guard row.mayRemove else { throw MoveInputError.invalid }
            choice = nil
        }
        guard (choice ?? CommitPolicy.lineItemExcludedValue) != document.confirmedFacts[path] else {
            throw MoveInputError.invalid
        }
        if row.id == QuoteFigureHistory.addKey && document.confirmedFacts[path] != nil {
            throw MoveInputError.reference
        }
        return try decisionEvent(
            path: path, operation: choice != nil ? .record : .omit, value: choice,
            basis: history.basis(path), usesSuggestion: row.candidate != nil && proposal != nil, context: context)
    }

    func checkListEvent(context: CommandContext) throws -> EventEnvelope {
        guard figures.canCheckList else { throw MoveInputError.invalid }
        return try decisionEvent(
            path: "lineItems", operation: .checkList, value: nil, basis: document.figureHistory.lineBasis,
            usesSuggestion: false, context: context)
    }

    private func decisionEvent(
        path: String, operation: QuoteFigureReviewedOperation, value: String?, basis: [UUID],
        usesSuggestion: Bool, context: CommandContext
    ) throws -> EventEnvelope {
        let id = document.id
        guard document.figureHistory.reading == readingID, basis.count <= QuoteFigureHistory.maximumBasis else {
            throw MoveInputError.reference
        }
        let (human, input) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let source = SourceRef(kind: .document, id: id.uuidString, locator: nil)
        let record = Provenance(
            source: source,
            extractor: .init(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
            confidence: nil)
        var references = input + [record]
        if usesSuggestion, let p = proposal {
            references.append(
                .init(
                    source: source,
                    extractor: .init(
                        kind: .model, task: p.task, taskVersion: nil,
                        model: p.model, promptVersion: nil, runId: p.runId), confidence: nil))
        }
        let event = QuoteFigureReviewed(
            type: "quote.figure_reviewed", documentId: id, readingId: readingID,
            factPath: path, operation: operation, value: value, basisIds: basis)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: document.householdId, streamType: .document, streamId: id,
            event: .quoteFigureReviewed(event), actor: human, provenance: references,
            proposalId: usesSuggestion ? proposal?.id : nil,
            context: context)
    }
}
