import Foundation
import HomerContracts

/// These are independent statements from a single invoice. An extra charge,
/// the estimated price and an expected deposit are never inputs to this math.
public struct BillInput: Equatable, Sendable {
    public var bill: String
    public var credit: String
    public var requested: String

    public init(bill: String = "", credit: String = "", requested: String = "") {
        self.bill = bill
        self.credit = credit
        self.requested = requested
    }

    public var isEmpty: Bool {
        [bill, credit, requested].allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

public struct BillComparison: Equatable, Sendable {
    public enum Entry: String, Sendable {
        case incomplete, zero, over, credits, above, consistent
    }

    public let bill: Int?
    public let credit: Int?
    public let requested: Int?
    public let linked: Int?
    public let net: Int?
    public let difference: Int?
    public let creditDifference: Int?
    public let entry: Entry

    init(_ input: BillInput, linked: Int?) throws {
        bill = try MoveMoney.parse(input.bill)?.amountCents
        credit = try MoveMoney.parse(input.credit)?.amountCents
        requested = try MoveMoney.parse(input.requested)?.amountCents
        self.linked = linked
        net = if let bill, let credit { bill - credit } else { nil }
        difference = if let net, net >= 0, let requested { requested - net } else { nil }
        creditDifference = if let linked, let credit { credit - linked } else { nil }
        if bill == nil || credit == nil || requested == nil { entry = .incomplete }
        else if let net, net < 0 { entry = .over }
        else if bill == 0 { entry = .zero }
        else if credit != (linked ?? 0) { entry = .credits }
        else if let difference, difference > 0 { entry = .above }
        else { entry = .consistent }
    }

    public var netTitle: String? {
        guard let net else { return nil }
        return net < 0 ? "Credits exceed full bill" : "Full bill less stated credits"
    }

    public var checks: [String] {
        var result: [String] = []
        if entry == .incomplete {
            result.append("Ask for all three figures in writing. Unknown amounts stay blank.")
        }
        if let net, net < 0 { result.append("The credits exceed this bill. Ask which charges and refunds they cover.") }
        if bill == 0 { result.append("Recheck the zero total before using this bill.") }
        if let gap = creditDifference, gap != 0 {
            result.append("The credit is \(MoveMoney.usd(abs(gap))) \(gap > 0 ? "higher" : "lower") than linked payments after refunds. Check each receipt.")
        } else if linked == nil, let credit, credit > 0 {
            result.append("There are no linked receipts to compare with that credit. Reconcile each payment and refund first.")
        }
        if let gap = difference {
            result.append(gap == 0 ? "The request matches the subtraction. Verify the charges and payee separately." :
                gap > 0 ? "They’re asking for \(MoveMoney.usd(gap)) more than the bill less credits. Ask what is missing from the invoice." :
                "They’re asking for \(MoveMoney.usd(-gap)) less than the bill less credits. Ask what will be billed later.")
        }
        return result
    }

    /// Only user-entered figures from this check. No names, prior records,
    /// regulator conclusions, legal demands, approval or promise to pay.
    public var readBack: String {
        var lines = ["Could you check these figures with me?"]
        if let bill { lines.append("Full bill before payments · \(MoveMoney.usd(bill)).") }
        if let credit { lines.append("Credits shown · \(MoveMoney.usd(credit)).") }
        if let requested { lines.append("Payment requested now · \(MoveMoney.usd(requested)).") }
        lines.append("Please send the itemized charges, receipts credited, the basis for any change and the timing of any later bill. This is a request for information only.")
        return lines.joined(separator: "\n")
    }
}

/// Illustrate an arithmetic relationship only. Use a cent interval instead
/// of choosing an undocumented rounding convention for the carrier.
public struct DeliveryExample: Equatable, Sendable {
    public enum Comparison: String, Sendable { case more, less, same, rounding }
    public let low: Int
    public let high: Int
    public let comparison: Comparison
    public let gross: Int

    init?(estimate: Int, gross: Int) {
        guard (1...MoveMoney.upperBound).contains(estimate), (1...MoveMoney.upperBound).contains(gross) else { return nil }
        let scaled = estimate * 11
        low = scaled / 10
        high = (scaled + 9) / 10
        self.gross = gross
        comparison = gross > high ? .more : gross < low ? .less : low == high ? .same : .rounding
    }
    public var formatted: String {
        low == high ? MoveMoney.usd(low) : "Between \(MoveMoney.usd(low)) and \(MoveMoney.usd(high))"
    }
    public var explanation: String {
        switch comparison {
        case .rounding: "The bill is within the rounding interval. Confirm how cents are handled."
        case .same: "The full bill equals this reference."
        case .more where low == high: "The full bill is \(MoveMoney.usd(gross - high)) above this reference."
        case .less where low == high: "The full bill is \(MoveMoney.usd(low - gross)) below this reference."
        case .more: "The full bill is above this interval. Confirm how cents are handled."
        case .less: "The full bill is below this interval. Confirm how cents are handled."
        }
    }
}

/// A short-lived eligibility snapshot, never an event. Changing routes,
/// offer versions, carrier checks, cargo or a receipt invalidates the review.
public struct DeliveryContext: Equatable, Sendable {
    private let move: MoveProjection?
    private let endpoints: [Address?]
    private let entryIDs: [UUID]
    private let inventory: ScopeInventory?
    private let checkedPieces: Int
    public let route: MoveRoute
    public let offer: Offer?
    public let block: DeliveryBlock?
    public let linked: Int?
    public let excluded: Int
    public let receiptWarning: String?

    public init(_ board: MoveBoard?, now: Date) {
        move = board?.move
        endpoints = [board?.origin?.address, board?.destination?.address]
        entryIDs = board?.entries.map(\.streamId) ?? []
        inventory = board.map(ScopeInventory.init)
        let cargo = board.map(Reconciliation.init)
        checkedPieces = cargo?.received ?? 0
        route = board?.route ?? .unknown
        offer = board?.selected
        let balance = board.map(MoveBalance.init)
        linked = (balance?.receipts.included ?? 0) > 0 ? balance?.linkedPaidCents : nil
        receiptWarning = balance?.receipts.warning
        excluded = balance?.unlinkedCount ?? 0
        block = Self.obstacle(board, cargo: cargo, now: now)
    }

    private static func obstacle(_ board: MoveBoard?, cargo: Reconciliation?, now: Date) -> DeliveryBlock? {
        guard let board else { return .agreement }
        guard board.usesMover else { return .service }
        guard [.washington, .interstate].contains(board.route) else { return .route }
        guard board.stage == .delivery else { return .stage }
        guard let offer = board.selected, offer.value.kind == .agreed else { return .agreement }
        let t = offer.value.terms
        guard t.written, let price = t.total, MoveMoney.isValid(price), price.amountCents > 0 else { return .agreement }
        guard t.quoteType == .nonbinding else { return .pricing }
        guard !t.blankFields, !t.cashOnly, (t.deposit?.amountCents ?? 0) <= price.amountCents else { return .paper }
        let handoff = HandoffCheck(board: board, offer: offer, now: now)
        guard t.role == .carrier, !t.needsSeparateCarrierCheck, handoff.concerns.isEmpty,
              handoff.gaps.isEmpty else { return .company }
        if let prior = offer.value.baselineId {
            // Recording an unchanged written estimate as agreed is a common path.
            guard let first = board.offers.first(where: { $0.id == prior }),
                  first.value.baselineId == nil, first.value.kind == .estimate,
                  first.value.terms == t else { return .revision }
        }
        if board.offers.contains(where: { other in
            other.id != offer.id && other.id != offer.value.baselineId &&
                (other.value.baselineId == offer.id || RegistryAssessment.same(other.value.terms.vendor, t.vendor))
        }) { return .revision }
        guard let cargo, !cargo.needsReceiptReview, cargo.missing == 0, cargo.damaged == 0, cargo.lines.count == cargo.expected.count,
              cargo.received == 0 || cargo.unchecked == 0 else { return .cargo }
        let scope = ScopeReview(board, offer: offer)
        if (scope.saved && scope.unchecked > 0) || !scope.differences.isEmpty || scope.excludedLines > 0 || scope.boxQuestion != nil ||
            scope.terms.contains(where: { $0.value?.treatment != .included }) ||
            board.scopes[offer.id]?.value.terms.contains(where: { $0.treatment != .included }) == true ||
            board.serviceTopics.contains(.storage) || board.serviceTopics.contains(.additionalStop) { return .scope }
        let chain = board.billingChain(for: offer.id)
        if board.charges.contains(where: { row in
            row.value.kind == .extraRequested && row.value.offerId.map(chain.contains) == true &&
                board.reading(for: row.id) != nil
        }) { return .scope }
        return nil
    }

    public var source: URL? {
        switch route {
        case .washington: PaymentGuide.Sources.localEstimate
        case .interstate: PaymentGuide.Sources.federalEstimate
        default: nil
        }
    }
    public var routeNote: String? {
        switch route {
        case .washington: PaymentGuide.wa
        case .interstate: PaymentGuide.federal
        default: nil
        }
    }

    public func compare(_ input: BillInput) throws -> BillComparison {
        try BillComparison(input, linked: linked)
    }

    /// Must be recomputed after editing any input. The current snapshot is
    /// supplied by the caller so a stale confirmation can never be reused.
    fileprivate func example(_ input: BillInput, checks: Set<DeliveryQuestion>, current: Self) -> DeliveryExample? {
        guard self == current, block == nil, checks == Set(DeliveryQuestion.allCases),
              let comparison = try? compare(input), comparison.entry == .consistent,
              let gross = comparison.bill, let price = offer?.value.terms.total?.amountCents else { return nil }
        return .init(estimate: price, gross: gross)
    }
}

/// A confirmation belongs to one set of figures. Even correcting a single
/// cent or changing a blank to zero requires another review.
public struct DeliveryReview: Sendable {
    public let original: DeliveryContext
    public var input = BillInput() {
        didSet {
            if input != oldValue { checks.removeAll() }
        }
    }
    public var checks = Set<DeliveryQuestion>()
    public init(_ context: DeliveryContext) { original = context }

    public func comparison(on current: DeliveryContext) throws -> BillComparison {
        guard current == original else { throw MoveInputError.reference }
        return try current.compare(input)
    }

    public func example(on current: DeliveryContext) -> DeliveryExample? {
        original.example(input, checks: checks, current: current)
    }
}
