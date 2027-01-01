import Foundation
import HomerContracts

/// Compare what is on the written offer with what is actually moving today.
/// Keep missing numbers unknown. No service defaults to included.
public struct ScopeReview: Sendable {
    public struct Difference: Identifiable, Sendable {
        public let piece: ScopePiece
        public let quoted: Int
        public var id: UUID { piece.id }
        public var title: String { "\(piece.label) · \(quoted) on offer, \(piece.quantity) on your list" }
    }
    /// These labels are for the private review. The shareable change
    /// summary uses a count of affected lines instead.
    public struct ItemRevision: Identifiable, Sendable {
        public let piece: ScopePiece
        public let prior: Int?
        public let current: Int?
        public var id: UUID { piece.id }
        public var detail: String {
            "\(prior.map(String.init) ?? "Unchecked") → \(current.map(String.init) ?? "Unchecked")"
        }
    }
    public let itemChanges: [ItemRevision]

    public struct Term: Identifiable, Sendable {
        public let id: MovingService
        public let value: OfferServiceTerm?
        public var summary: String { value?.summary ?? "Unchecked" }
        public var open: Bool {
            guard let value else { return true }
            return value.treatment != .included && !(value.treatment == .extra && value.low != nil && value.high != nil)
        }
    }
    public let saved: Bool
    public let differences: [Difference]
    public let terms: [Term]
    public let outsideServices: [OfferServiceTerm]
    public let looseCount: Int
    public let unchecked: Int
    public let excludedLines: Int
    public let quotedBoxes: Int?
    public let plannedBoxes: Int?
    public let boxQuestion: String?
    public let access: [String]
    public let servicesReviewed: Bool
    public let price: BidPrice
    public let lowerCents: Int?
    public let upperCents: Int?
    public let changes: [TermChange]

    public init(_ board: MoveBoard, offer: Offer) {
        let scope = board.scopes[offer.id]?.value
        let list = ScopeInventory(board)
        saved = scope != nil
        let required = board.serviceTopics
        servicesReviewed = board.requirements != nil
        access = board.requirements?.value.locations ?? []
        let answers = Dictionary((scope?.counts ?? []).map { ($0.itemId, $0.quantity) }, uniquingKeysWith: { first, _ in first })
        looseCount = list.loose.count
        unchecked = list.loose.filter { answers[$0.id] == nil }.count
        excludedLines = answers.count - (looseCount - unchecked)
        differences = list.loose.compactMap { piece in
            guard let amount = answers[piece.id], amount != piece.quantity else { return nil }
            return .init(piece: piece, quoted: amount)
        }
        let quoted = scope?.quotedBoxes
        let planned = list.planned(scope?.boxBasis ?? .automatic, manual: scope?.plannedBoxes)
        quotedBoxes = quoted
        plannedBoxes = planned
        if let planned, let quoted, planned != quoted {
            boxQuestion = "Boxes · \(quoted) on the offer, \(planned) planned."
        } else if list.ambiguous && planned == nil {
            boxQuestion = "Choose a box count. Your inventory and numbered boxes may overlap."
        } else if let planned, quoted == nil {
            boxQuestion = "Check how many of your \(planned) planned boxes are included."
        } else if planned == nil, let quoted {
            boxQuestion = "Confirm your box count against the \(quoted) on the offer."
        } else if scope?.boxBasis == .numbered && list.numbered == 0 && list.listed == 0 {
            boxQuestion = "You have no numbered boxes yet. Check whether this offer needs carton details."
        } else if let basis = scope?.boxBasis, basis != .automatic, planned == nil {
            boxQuestion = "Recheck your selected box count. Its source is no longer available."
        } else {
            boxQuestion = nil
        }
        terms = required.map { service in .init(id: service, value: scope?.terms.first { $0.service == service }) }
        outsideServices = (scope?.terms ?? []).filter { !required.contains($0.service) }
        price = .init(offer: offer, terms: terms)
        lowerCents = price.subtotal?.lowerBound
        upperCents = price.subtotal?.upperBound

        var changes: [TermChange] = []
        var itemChanges = [ItemRevision]()
        if let prior = offer.value.baselineId.flatMap({ board.scopes[$0]?.value }), let scope {
            let earlier = Dictionary(prior.counts.map { ($0.itemId, $0.quantity) }, uniquingKeysWith: { first, _ in first })
            let common = list.loose.filter { earlier[$0.id] != answers[$0.id] }
            itemChanges = common.map { ItemRevision(piece: $0, prior: earlier[$0.id], current: answers[$0.id]) }
            if !common.isEmpty {
                let changed = common.count
                let had = common.compactMap { earlier[$0.id] }
                let now = common.compactMap { answers[$0.id] }
                func detail(_ counts: [Int]) -> String {
                    let recorded = counts.map(String.init).joined(separator: ", ")
                    return counts.count == changed && counts.count <= 4
                        ? "Recorded counts · " + recorded : "\(counts.count) reviewed, \(counts.reduce(0,+)) units"
                }
                changes.append(.init(field: "Counts on \(changed) inventory \(changed == 1 ? "line" : "lines")", before: detail(had), after: detail(now)))
            }
            if prior.quotedBoxes != scope.quotedBoxes {
                changes.append(.init(field: "Box count", before: prior.quotedBoxes.map(String.init) ?? "Unchecked",
                                     after: scope.quotedBoxes.map(String.init) ?? "Unchecked"))
            }
            for service in MovingService.allKnown {
                let before = prior.terms.first { $0.service == service }
                let after = scope.terms.first { $0.service == service }
                if before != after {
                    changes.append(.init(field: service.label, before: before?.summary ?? "Unchecked", after: after?.summary ?? "Unchecked"))
                }
            }
        }
        self.changes = changes
        self.itemChanges = itemChanges
    }

    public var openServices: [Term] { terms.filter(\.open) }
    public var includedLines: Int { looseCount - unchecked - differences.count }
    public var scopeSummary: String {
        var details: [String] = []
        if looseCount > 0 { details.append("\(includedLines)/\(looseCount) loose lines agree") }
        if let plannedBoxes, let quotedBoxes { details.append("\(quotedBoxes)/\(plannedBoxes) boxes quoted") }
        if !terms.isEmpty { details.append("\(openServices.count) of \(terms.count) services need details") }
        return details.isEmpty ? (saved ? "No comparable counts yet" : "Check items and services") : details.joined(separator: " · ")
    }

    public var arithmetic: String {
        guard let lowerCents, let upperCents else { return price.base == 0 ? "Check the zero total" : "Base price missing" }
        return lowerCents == upperCents ? MoveMoney.usd(lowerCents) : "\(MoveMoney.usd(lowerCents))–\(MoveMoney.usd(upperCents))"
    }

    public var method: String {
        "Quoted total plus only the separate charges entered for selected services. A deposit is part of the price. Exclusions, unclear charges, inventory changes and unreviewed services remain outside this subtotal. Confirm costs and scope in writing."
    }

    public var findings: [String] {
        var lines: [String] = []
        if !differences.isEmpty { lines.append("Counts differ on \(differences.count) loose inventory \(differences.count == 1 ? "line" : "lines").") }
        if let boxQuestion { lines.append(boxQuestion) }
        if !openServices.isEmpty { lines.append("Check exclusions and prices for " + openServices.map { $0.id.label.lowercased() }.joined(separator: ", ") + ".") }
        if !outsideServices.isEmpty {
            let labels = outsideServices.map { $0.service.label.lowercased() }.joined(separator: ", ")
            lines.append("Outside your current needs and subtotal · \(labels). Recheck those terms.")
        }
        if excludedLines > 0 { lines.append("\(excludedLines) previously compared lines are outside today’s loose inventory. Recheck the written list.") }
        if unchecked > 0 { lines.append("Check \(unchecked) loose inventory \(unchecked == 1 ? "line" : "lines") against this offer.") }
        return lines
    }

    public var questions: [String] {
        var requests: [String] = []
        if !differences.isEmpty {
            let omitted = differences.filter { $0.quoted == 0 }.count
            let zero = omitted == 0 ? "" : ", including \(omitted) \(omitted == 1 ? "omission" : "omissions")"
            let n = differences.count
            requests.append("I found \(n) different item \(n == 1 ? "count" : "counts")\(zero).")
        }
        if unchecked > 0 {
            requests.append("I still need to check the quantity on \(unchecked) \(unchecked == 1 ? "line" : "lines") of my inventory.")
        }
        if let plannedBoxes, let quotedBoxes, plannedBoxes != quotedBoxes {
            requests.append("Your list shows \(quotedBoxes) boxes. I expect \(plannedBoxes).")
        } else if let plannedBoxes, quotedBoxes == nil {
            requests.append("Please confirm how many of my \(plannedBoxes) planned boxes are covered.")
        } else if boxQuestion != nil {
            requests.append("Please confirm the box count and how you charge for additional cartons.")
        }
        if !differences.isEmpty || unchecked > 0 || excludedLines > 0 ||
            (plannedBoxes != nil && quotedBoxes != nil && plannedBoxes != quotedBoxes) {
            requests.append("Please send an updated item-by-item list and confirm the full price in writing.")
        }
        if !openServices.isEmpty {
            requests.append("Please specify what is included, any exclusions and the full rates for " +
                            openServices.map { $0.id.label.lowercased() }.joined(separator: ", ") + ".")
        }
        if !outsideServices.isEmpty {
            let labels = outsideServices.map { $0.service.label.lowercased() }.joined(separator: ", ")
            requests.append("Are there still any charges for \(labels) on the revised plan?")
        }
        if price.extras != nil {
            requests.append("Please confirm that the separately priced items are additional to the stated total and identify any overlap.")
        }
        return requests
    }

    /// Only an explicit per-draft opt-in includes the labels. No room, value
    /// flag, street, serial, warranty or notes are copied.
    public func discrepancyRequest(includeLabels: Bool) -> String {
        var rows = ["Hello, I’m comparing the written scope of this offer."] + questions
        if includeLabels && !differences.isEmpty {
            rows.append("Please review these counts.\n" + differences.map {
                "• \($0.piece.label) · \($0.quoted) on your list, \($0.piece.quantity) expected"
            }.joined(separator: "\n"))
        }
        if questions.isEmpty { rows.append("Please confirm the inventory, services, exclusions and full price in writing.") }
        rows.append("Thank you.")
        return ClassERedaction.redactClassE(rows.joined(separator: "\n\n"))
    }
}
