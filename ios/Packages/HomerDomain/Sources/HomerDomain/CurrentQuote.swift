import Foundation
import HomerContracts

/// A projected analysis is history. To show or reuse an opinion, combine the
/// current facts and move in one snapshot, including edits received by sync.
public struct CurrentQuote: Sendable {
    public let document: DocumentProjection
    public let effective: EffectiveQuoteExtraction
    public let analysis: QuoteAnalysis
    public let evidence: InventoryEvidence
    public let inventoryIDs: Set<UUID>

    public var flags: [QuoteRiskFlag] { QuoteAnalysisReverseMapper.riskFlags(from: analysis.flags) }
    public var notes: [QuoteRiskCheckNote] { QuoteAnalysisReverseMapper.checkNotes(from: analysis.checkNotes) }
}

extension DocumentProjection {
    /// Older builds could commit a liability option from a per-pound freight
    /// line. Keep the original for inspection, withhold it from current terms.
    public var reviewedExtraction: EffectiveQuoteExtraction? {
        figures.effective(in: self)
    }
}

/// One inventory decision across all documents on this board. Check the
/// suggested match against the mover's own survey and final inventory.
public struct QuoteShipment: Sendable {
    public let route: MoveRoute
    public let inventoryIDs: Set<UUID>
    public let items: [InventoryItemSummary]
    public let question: String?
    public let countEstimated: Bool
    private let documents: [UUID: DocumentProjection]

    public init(_ board: MoveBoard) {
        route = board.route
        documents = Dictionary(board.documents.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let members = board.boxes.flatMap(\.itemIds)
        let packed = Set(members)
        let moving = board.moving
        let loose = moving.filter { !packed.contains($0.id) }
        inventoryIDs = Set(moving.map(\.id)).union(board.boxes.map(\.id))
        countEstimated = loose.contains(where: \.quantityIsEstimate)
        if members.count != packed.count {
            question =
                "A piece appears more than once in the box list. Check each carton before comparing shipment counts."
            items = []
        } else if !board.boxes.isEmpty && loose.contains(where: { $0.category == .boxes }) {
            question =
                "You have numbered cartons and a separate box estimate. Check which count the mover used before comparing them."
            items = []
        } else {
            question = nil
            var summary = loose.map(\.inventorySummary)
            if !board.boxes.isEmpty {
                // Contents are accounted for by the carton, with no invented
                // package dimensions or household-to-estimate volume ratio.
                summary.append(
                    .init(
                        label: "Numbered boxes", category: .boxes, quantity: board.boxes.count,
                        volumeRange: nil, weightRange: nil))
            }
            items = summary
        }
    }

    /// Facts, open questions and the planning scenario must refer to one
    /// snapshot. A missing local suggestion cannot turn an open amount into
    /// a usable price or a clean "not stated" on another household phone.
    public func comparisonInput(for id: UUID, review: QuoteReview?, now: Date) -> QuoteComparisonInput? {
        guard let document = documents[id], document.kind == .quote else { return nil }
        let updated = current(id, now: now)
        let local = review?.document == document ? review : nil
        var candidates = (local?.proposal?.candidates ?? []).filter {
            !CommitPolicy.isFigure($0.factPath) && QuoteStop(rawValue: $0.factPath) == nil
        }
        for stop in (local?.schedule ?? document.quoteSchedule).rows where stop.needsReview {
            candidates.append(.init(factPath: stop.id, displayValue: stop.label, verified: false, reason: stop.explanation))
        }
        if let price = (local?.figures ?? document.figures).figure("total"), price.needsReview {
            candidates.append(.init(factPath: "total", displayValue: "Check total", verified: false, reason: price.reason))
        }
        return QuoteComparisonInput(
            documentId: id, extraction: updated?.effective.extraction,
            confirmedFacts: document.confirmedFacts.filter { !CommitPolicy.isFigure($0.key) && QuoteStop(rawValue: $0.key) == nil },
            reviewCandidates: candidates,
            vendorRegistration: RegistryAssessment(route: route, document: document, now: now).registration,
            analysis: updated?.analysis)
    }

    public func current(_ id: UUID, now: Date) -> CurrentQuote? {
        guard let doc = documents[id], doc.kind == .quote else { return nil }
        let figures = doc.figures
        guard let effective = figures.effective(in: doc) else { return nil }
        let raw = effective.extraction
        let reg = route == .interstate ? doc.vendorRegistration : nil
        // A dated adverse result is still useful as a question. An older or
        // unrelated record cannot establish this company's identity or role.
        let assessment = RegistryAssessment(route: route, document: doc, now: now)
        let adverse = reg.flatMap { r -> VendorRegistration? in
            guard r.source.isFederal,
                r.operatingStatus != .active || !r.allowedToOperate || r.outOfServiceOn != nil,
                RegistryAssessment.matchesIdentifiers(raw, r),
                let name = raw.vendor.name?.value,
                [r.legalName, r.dbaName].compactMap({ $0 }).contains(where: { RegistryAssessment.same(name, $0) }),
                (0...30 * 86_400).contains(now.timeIntervalSince(r.checkedAt))
            else { return nil }
            return r
        }
        let evidence = InventoryEvidence(doc)
        let written = WrittenComparison(evidence: evidence, household: items)
        let baseline = QuoteAnalysisWiring.computeAnalysis(
            effectiveExtraction: effective,
            vendorRegistration: adverse ?? assessment.registration, householdItems: items, route: route,
            inventoryMatch: written.match)
        var notes = baseline.checkNotes
        func ask(_ rule: QuoteAnalysisRiskRule, _ key: String, _ text: String) {
            notes.append(.init(rule: rule, factPaths: [key], note: text))
        }
        var flags = baseline.flags
        if figures.figure("total")?.needsReview == true {
            flags.removeAll { $0.rule == .noTotalStated }
            ask(.noTotalStated, "total", "Check the full move price on the original. A rate, balance or competing total needs review.")
        }
        if figures.figure("deposit")?.needsReview == true {
            ask(.highDeposit, "deposit", "Check the deposit amount and when it is due before paying.")
        }
        if let reason = figures.breakdownNote {
            ask(.lineItemsDontAddUp, "lineItems", reason)
        }
        let units = figures.fields.filter {
            ($0.id == "estimatedWeightLb" || $0.id == "estimatedVolumeCuFt") && $0.needsReview
        }.map(\.id)
        if !units.isEmpty {
            notes.append(.init(rule: .inventoryGaps, factPaths: units,
                note: "Check the shipment size and units on the written estimate before using them."))
        }
        if let question { ask(.inventoryGaps, "inventory", question) }
        if countEstimated {
            ask(
                .inventoryGaps, "inventory",
                "Some of your counts are still estimates. Check them before relying on the comparison.")
        }
        if let reason = written.question {
            ask(.inventoryGaps, "inventory", reason)
        }
        if !effective.verifiedFactPaths.contains("valuation") {
            ask(
                .releasedValueProtection, "valuation",
                "Check the actual valuation language and any signed choice. A per-pound freight rate alone cannot show protection."
            )
        }
        if let listing = assessment.registration {
            let role = QuoteAnalysisWiring.resolveVendorRole(quote: raw, registration: listing)
            if (role == .carrier && raw.vendor.role.value == .broker)
                || (role == .broker && raw.vendor.role.value == .carrier)
            {
                ask(
                    .brokerOnly, "vendor.role",
                    "The quote and the FMCSA lookup on \(listing.savedDate) indicate different roles. Confirm who will handle this move."
                )
            }
        } else if raw.vendor.role.value == .unknown {
            ask(
                .brokerOnly, "vendor.role",
                "Confirm whether the company will carry the shipment or arrange for another company to do so.")
        }
        if let reg, adverse == nil && assessment.registration == nil {
            let mismatch = QuoteAnalysisWiring.identifiersMismatch(quote: raw, registration: reg)
            ask(
                mismatch ? .identifierMismatch : .vendorNotAuthorizedOrOutOfService,
                mismatch ? "vendor.usdot" : "vendor.role", assessment.text)
        }
        var comparison = baseline.inventoryComparison
        if let c = comparison, !c.withinComparisonLimits {
            comparison = nil
            ask(
                .inventoryGaps, "inventory",
                "The grouped counts are too large to compare here. Ask for an itemized inventory and check each quantity."
            )
        }
        let analysis = QuoteAnalysis(
            inventoryComparison: comparison, flags: flags, checkNotes: notes,
            costRange: baseline.costRange)
        return CurrentQuote(document: doc, effective: effective, analysis: analysis, evidence: evidence, inventoryIDs: inventoryIDs)
    }
}

extension MoveBoard {
    public func currentQuote(_ id: UUID, now: Date) -> CurrentQuote? {
        QuoteShipment(self).current(id, now: now)
    }

    public func currentQuoteFlags(now: Date) -> [(documentId: UUID, flag: QuoteRiskFlag)] {
        guard documents.contains(where: { $0.quoteExtraction != nil }) else { return [] }
        let shipment = QuoteShipment(self)
        return documents.flatMap { doc in
            (shipment.current(doc.id, now: now)?.flags ?? []).map { (documentId: doc.id, flag: $0) }
        }
    }
}

extension QuoteAnalysisInventoryComparison {
    // Several valid source rows can exceed one wire field when folded
    // together. Do not truncate their quantities or store an invalid value.
    var withinComparisonLimits: Bool {
        matched.count <= 500 && missing.count <= 500 && extra.count <= 500
            && (0...100_000).contains(quotedBoxCount) && (0...100_000).contains(estimatedBoxCount)
            && (matched + missing).allSatisfy { (0...500).contains($0.householdQuantity) && (0...500).contains($0.quotedQuantity) }
            && extra.allSatisfy { (0...500).contains($0.quantity) }
    }

    public var differences: [String] {
        var rows = missing.map {
            $0.quotedQuantity == 0
                ? "\($0.label) · check inclusion for \($0.householdQuantity) on your list"
                : "\($0.label) · \($0.quotedQuantity) of \($0.householdQuantity) on the quote"
        }
        rows += matched.compactMap {
            $0.quotedQuantity > $0.householdQuantity
                ? "\($0.label) · \($0.quotedQuantity) on the quote, \($0.householdQuantity) on your list" : nil
        }
        rows += extra.map { "\($0.description) · \($0.quantity) on the quote only" }
        if quotedBoxCount != estimatedBoxCount {
            rows.append(quotedBoxCount == 0
                ? "Boxes · check inclusion for \(estimatedBoxCount) on your list"
                : "Boxes · \(quotedBoxCount) on the quote, \(estimatedBoxCount) on your list")
        }
        return rows
    }

    public var heading: String {
        let count = differences.count
        if count == 0 { return "Counts agree on the lines compared" }
        return "\(count) \(count == 1 ? "difference" : "differences") to check with the mover"
    }
}
