import Foundation
import HomerContracts

/// A finding can lead to the private record that produced it. The question
/// is separate and comes only from fixed text and amounts on this version.
public struct BidPrompt: Sendable, Equatable {
    public enum Kind: Int, Sendable {
        case dispute, related, payment, document, identity, amount, access, work, price, protection, schedule, verify
    }
    public let kind: Kind
    public let source: UUID
    public let label: String
    public let detail: String
    let question: String?
    public var disputed: Bool { kind == .dispute || kind == .related }
}

public struct BidSide: Identifiable, Sendable {
    public var id: UUID { offer.id }
    public let offer: Offer
    public let letter: String
    public let number: Int
    public let omission: BidComparison.Omission?
    public let scope: ScopeReview
    public let handoff: HandoffCheck
    public let access: [String]
    public let prompts: [BidPrompt]
    public var label: String { "\(letter) · #\(number)" }
    public var price: BidPrice { scope.price }

    public var counts: String {
        let missed = scope.differences.filter { $0.quoted == 0 }.count
        let short = scope.differences.filter { $0.quoted > 0 && $0.quoted < $0.piece.quantity }.count
        let high = scope.differences.count - missed - short
        if scope.looseCount == 0 && scope.excludedLines == 0 { return "No loose items to check yet" }
        var lines = ["\(scope.includedLines) of \(scope.looseCount) match"]
        for (value, name) in [
            (missed, "omitted"), (short, "short"), (high, "above list"), (scope.unchecked, "unchecked"),
            (scope.excludedLines, "outside list"),
        ] where value > 0 {
            lines.append("\(value) \(name)")
        }
        return lines.joined(separator: " · ")
    }

    public var boxes: String {
        "\(scope.quotedBoxes.map(String.init) ?? "?") quoted · \(scope.plannedBoxes.map(String.init) ?? "?") planned"
    }
    public var serviceStatus: String {
        if !scope.servicesReviewed { return "Check which services you need" }
        if scope.terms.isEmpty { return "No services selected" }
        let excluded = scope.terms.filter { $0.value?.treatment == .excluded }.count
        return "\(excluded) excluded · \(scope.openServices.count - excluded) unpriced or unclear"
    }

    public var questions: [String] {
        var seen = Set<String>()
        return Array(prompts.compactMap(\.question).filter { seen.insert($0).inserted }.prefix(3))
    }
    public var draft: String {
        let total = price.base.map { " showing \(MoveMoney.usd($0))" } ?? ""
        let intro = "Hello, could you confirm these points in writing for the moving offer\(total)?"
        return intro + "\n\n" + questions.map { "• " + $0 }.joined(separator: "\n") + "\n\nThank you."
    }

    init(_ board: MoveBoard, index: Int, letter: String, providers: BidComparison, now: Date) {
        let offer = board.offers[index]
        let t = offer.value.terms
        let scope = ScopeReview(board, offer: offer)
        let access = board.conflicts(pickup: t.pickup, delivery: t.delivery)
        let handoff = HandoffCheck(board: board, offer: offer, now: now)
        let omission = providers.omission(offer.id)
        self.offer = offer
        self.letter = letter
        number = index + 1
        self.omission = omission
        self.scope = scope
        self.handoff = handoff
        self.access = access

        var steps: [BidPrompt] = []
        func add(_ kind: BidPrompt.Kind, _ text: String, _ question: String) {
            steps.append(
                .init(
                    kind: kind, source: offer.id, label: "\(letter) · #\(index + 1)", detail: text, question: question))
        }
        // Older versions are attributed by ID in BidPair. Never count a
        // favorable check on another offer as a check of this company.
        let verify = "Which office issued this offer, who takes custody and what legal name must be on the receipt?"
        for party in handoff.parties {
            for issue in party.concerns { add(.dispute, party.name + " · " + issue, verify) }
        }
        if let deposit = t.deposit, let total = t.total, deposit.amountCents > total.amountCents {
            add(
                .payment, "The deposit exceeds the quoted total. Check both figures before paying.",
                "Why is the deposit larger than the total and which amount is correct?")
        }
        if t.cashOnly {
            add(
                .payment, "Confirm the cash-only request independently.",
                "What other payment methods do you accept and how will I get a receipt?")
        }
        if t.blankFields {
            add(
                .document, "Resolve blank fields before signing.", "Please send a complete copy and explain any blanks."
            )
        }
        if omission == .reference || omission == .proposed {
            add(
                .document, omission?.detail ?? "",
                "Which version is current and what has changed from the earlier paperwork?")
        }
        if t.role == .unknown || (t.role != .carrier && t.carrier == nil)
            || (t.role == .carrier && t.needsSeparateCarrierCheck)
        {
            add(
                .identity, "Clarify who takes custody and check each legal name.",
                "Who is arranging this move and which company will transport my belongings?")
        }
        if !handoff.gaps.isEmpty && handoff.parties.allSatisfy({ $0.concerns.isEmpty }) {
            add(
                .identity, "Check the registration, authority and payee through an independently listed office.",
                "Please confirm each company’s role, legal name, registration and the name of the payee.")
        }
        if !t.written || !t.surveyed || (scope.price.base ?? 0) == 0 {
            add(
                .amount, "Confirm the survey and written amount.",
                "Please send a complete written estimate based on a survey, including the item list and total price.")
        }
        if let first = access.first {
            add(.access, first, "Could you confirm pickup and delivery appointments and any charges for changing them?")
        }
        if let extras = scope.price.extras {
            add(
                .price, "Confirm the separate charges of \(BidPrice.display(extras)).",
                "Is \(BidPrice.display(extras)) in separate charges already part of your total? Please send the full price."
            )
        }
        let noInventory = scope.looseCount == 0 && scope.plannedBoxes == nil
        if noInventory || !scope.saved || !scope.differences.isEmpty || scope.unchecked > 0 || scope.excludedLines > 0
            || scope.boxQuestion != nil
        {
            add(
                .work, "Check the item list and carton count.",
                "Please confirm the current item and carton counts and any charges for changes.")
        }
        if !scope.servicesReviewed || !scope.openServices.isEmpty || !scope.outsideServices.isEmpty {
            add(
                .work, "Check services, exclusions and unpriced work.",
                "Which services are included or excluded and what are the remaining charges?")
        }
        if [.hourly, .nonbinding, .unknown].contains(t.quoteType) {
            add(
                .price, "The price may change.",
                "What determines the final charge and how will we agree to any increase before work?")
        }
        if t.deposit?.amountCents != 0 || t.cancellationOn == nil {
            add(
                .price, "Confirm deposit, refunds and cancellation.",
                "How much is required up front, how is it credited and what are the cancellation deadlines and fees?")
        }
        if t.valuation != .fullValue {
            add(
                .protection, "Check protection for loss and damage.",
                "Which valuation options, limits, exclusions and claims procedures apply?")
        }
        if t.pickup == nil || t.delivery == nil {
            add(
                .schedule, "Confirm pickup and delivery dates.",
                "What are the earliest and latest dates for pickup and delivery?")
        }
        if steps.isEmpty { add(.verify, "Reconfirm crew and payee before handoff.", verify) }
        prompts = steps
    }
}
