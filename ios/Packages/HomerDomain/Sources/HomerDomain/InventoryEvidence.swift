import Foundation
import HomerContracts

/// One supported statement, independent of household membership or a
/// customer's interpretation of what the mover has agreed to take.
public struct InventorySourceRow: Equatable, Identifiable, Sendable {
    public let documentID: UUID
    public let digest: String
    public let index: Int
    public let label: String
    public let quantity: Int
    public let span: Span
    public var id: String { "inventory[\(index)]" }
    public var title: String { "\(quantity) × \(label)" }
    public func current(_ doc: DocumentProjection) -> Bool {
        doc.id == documentID && doc.sha256 == digest && InventoryEvidence(doc).rows.contains(self)
    }
}

/// A separate rule on the same reading records how many rows entered
/// local verification, including those dropped before storage. This is
/// provenance, not a certification of a mover or the contents of a PDF.
public struct InventoryEvidence: Equatable, Sendable {
    public let rows: [InventorySourceRow]
    public let question: String?

    static func marker(document: UUID, count: Int, run: UUID, review: QuotePageReview?) -> Provenance {
        let details = review.map { " · " + $0.description } ?? ""
        return .init(
            source: .init(
                kind: .document, id: document.uuidString,
                locator: .init(
                    page: nil, section: "Inventory lines checked\(details) · \(count)", quote: nil, charStart: nil, charEnd: nil,
                    frameMs: nil, boundingBox: nil)),
            extractor: .init(
                kind: .rule, task: "printed_goods", taskVersion: review == nil ? "1" : "2", model: nil, promptVersion: nil, runId: run),
            confidence: nil)
    }

    static func checks(_ envelope: EventEnvelope, for document: DocumentProjection) -> (inventory: Int?, figures: QuoteFigureAudit?) {
        let unchecked: (Int?, QuoteFigureAudit?) = (nil, nil)
        guard case .quoteExtracted(let payload) = envelope.event,
            payload.documentId == document.id, envelope.streamId == document.id, envelope.streamType == .document,
            envelope.householdId == document.householdId, envelope.actor.kind == .ai,
            (2...3).contains(envelope.provenance.count), let reading = envelope.provenance.first,
            reading.source.kind == .document, UUID(uuidString: reading.source.id) == document.id,
            reading.extractor.kind == .model, reading.extractor.task == "extract_quote",
            let run = reading.extractor.runId
        else { return unchecked }
        var rules = envelope.provenance.dropFirst()
        var figures: QuoteFigureAudit?
        if let first = rules.first, first.extractor.task == "quote_figures" {
            guard let audit = QuoteFigureAudit.parse(
                first, document: document.id, run: run, reading: envelope.id, quote: payload.extraction, pageCount: document.pageCount)
            else { return unchecked }
            rules = rules.dropFirst()
            figures = audit
        }
        if rules.isEmpty { return (nil, figures) }
        guard rules.count == 1, let fact = rules.first,
            let section = fact.source.locator?.section, section.utf8.count <= 64,
            let last = section.split(separator: " ").last,
            let count = Int(last), (0...500).contains(count), count >= payload.extraction.inventory.count,
            fact == marker(document: document.id, count: count, run: run, review: figures?.review)
        else { return unchecked }
        // Older rules checked only pages with a proposed row. In a
        // multi-page PDF an uncited picture could repeat or exclude it.
        if figures?.review == nil && document.pageCount != 1 { return (nil,figures) }
        if figures?.review?.complete == false && !payload.extraction.inventory.isEmpty { return (nil,figures) }
        return (count, figures)
    }

    public init(_ doc: DocumentProjection) {
        let values = doc.quoteExtraction?.inventory ?? []
        let invalid = "Check quantities in the original document. This reading cannot support a count comparison."
        func held(_ message: String) -> Self { .init(rows: [], question: message) }
        if values.contains(where: { $0.quantity == nil }) {
            self = held("A listed entry has no stated count. Ask for the quantity in writing.")
            return
        }
        if doc.figureAudit?.review?.complete == false && (doc.inventoryRowsChecked ?? 0) > 0 {
            self = held("Homer could not read every page image. Compare quantities with the original list before using them.")
            return
        }
        guard let count = doc.inventoryRowsChecked else {
            self = held(
                "Check the itemized list. This reading has no recorded check of quantities against the printed rows.")
            return
        }
        guard doc.kind == .quote, doc.quoteExtraction != nil, (0...500).contains(count), count >= values.count else {
            self = held(invalid)
            return
        }
        if count == 0 {
            self = held("No itemized counts were read. Ask for a written inventory with quantities.")
            return
        }
        var rows = [InventorySourceRow]()
        var seen = Set<String>()
        for (i, entry) in values.enumerated() {
            guard let span = entry.span, (1...1000).contains(doc.pageCount), (1...doc.pageCount).contains(span.page),
                let line = CountLine.read(span.quote), line.count == entry.quantity,
                line.label.lowercased() == CountLine.compact(entry.description).lowercased(),
                seen.insert(InventoryCitation.identity(line.label)).inserted
            else {
                self = held(invalid)
                return
            }
            rows.append(
                .init(
                    documentID: doc.id, digest: doc.sha256, index: i, label: line.label, quantity: line.count,
                    span: span))
        }
        let note =
            count > rows.count
            ? "\(rows.count) of \(count) proposed lines passed the printed count check. Compare the whole list before relying on these quantities."
            : nil
        self.init(rows: rows, question: note)
    }

    private init(rows: [InventorySourceRow], question: String?) {
        self.rows = rows
        self.question = question
    }

    public var explanation: String {
        "Counts come from individual lines checked against the PDF text and rendered page. The reader can miss items. Check the survey and all exclusions. Your saved comparison stays separate."
    }
}

struct WrittenComparison {
    let match: InventoryMatchResult?
    let question: String?

    init(evidence: InventoryEvidence, household: [InventoryItemSummary]) {
        let held: String? = evidence.question
        if let held {
            self.init(question: held)
            return
        }
        if household.isEmpty {
            self.init(question: nil)
            return
        }
        let limits = "These counts are too large to compare here. Check the quantities in the original list."
        let ambiguous =
            "More than one item could use the same count. Compare each room and the carton total with the written inventory."
        var goods = [String: InventorySourceRow]()
        var boxed: Int?
        for row in evidence.rows {
            if CountLine.carton(row.label) {
                guard boxed == nil else {
                    self.init(question: ambiguous)
                    return
                }
                boxed = row.quantity
            } else {
                let key = CountLine.key(row.label)
                guard row.quantity <= 500 else {
                    self.init(question: limits)
                    return
                }
                guard goods[key] == nil else {
                    self.init(question: ambiguous)
                    return
                }
                goods[key] = row
            }
        }
        var matches = [MatchedInventoryItem]()
        var missing = [MissingInventoryItem]()
        var expectedBoxes = 0
        var checked = Set<String>()
        let loose = household.filter { $0.category != .boxes }
        guard loose.count <= 500 else {
            self.init(question: limits)
            return
        }
        for piece in household {
            guard (1...100_000).contains(piece.quantity) else {
                self.init(question: limits)
                return
            }
            if piece.category == .boxes {
                expectedBoxes += piece.quantity
                guard expectedBoxes <= 100_000 else {
                    self.init(question: limits)
                    return
                }
                continue
            }
            guard piece.label.count <= 200, piece.quantity <= 500 else {
                self.init(question: limits)
                return
            }
            let raw = piece.label
            let name = CountLine.householdLabel(raw)
            let key = CountLine.key(name)
            guard !key.isEmpty, checked.insert(key).inserted, !CountLine.carton(name) else {
                self.init(question: ambiguous)
                return
            }
            let counted = goods.removeValue(forKey: key)?.quantity ?? 0
            let weight = piece.quantity == 1 ? piece.weightRange : nil
            if counted >= piece.quantity {
                matches.append(
                    .init(
                        label: raw, category: piece.category, householdQuantity: piece.quantity,
                        quotedQuantity: counted, weightRange: weight))
            } else {
                missing.append(
                    .init(
                        label: raw, category: piece.category, householdQuantity: piece.quantity,
                        quotedQuantity: counted, weightRange: weight))
            }
        }
        if expectedBoxes > 0 && boxed == nil
            && goods.values.contains(where: { row in
                let label = row.label.lowercased()
                return CountPatterns.cartons.contains {
                    label.hasPrefix($0 + " ") || label.hasPrefix($0 + ",") || label.hasPrefix($0 + "-")
                }
            })
        {
            self.init(
                question:
                    "The list describes particular boxes. Check for a total and separate cartons before comparing them."
            )
            return
        }
        let extra = goods.values.map { ExtraQuoteItem(description: $0.label, quantity: $0.quantity) }.sorted {
            $0.description < $1.description
        }
        self.init(
            match: .init(
                matched: matches.sorted { $0.label < $1.label }, missing: missing.sorted { $0.label < $1.label },
                extra: extra,
                boxes: .init(quotedCount: boxed ?? 0, estimatedCount: expectedBoxes)), question: nil)
    }

    private init(match: InventoryMatchResult? = nil, question: String?) {
        self.match = match
        self.question = question
    }
}
