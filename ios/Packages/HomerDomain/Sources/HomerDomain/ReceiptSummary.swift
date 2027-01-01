import Foundation
import HomerContracts

/// A private explanation of how receipts on earlier written versions
/// contributed to one reference. No payment is moved or amended.
struct BillingTrail: Sendable {
    enum Difference: String, Sendable {
        case name = "The company name changed."
        case role = "The company’s role changed."
        case carrier = "The named carrier changed."
        case number = "The registration changed."
        case missing = "The company details are incomplete."
    }

    private(set) var included = Set<UUID>()
    private(set) var earlier = Set<UUID>()
    private(set) var boundary: String?
    private(set) var difference: Difference?
    init(_ offers: [Offer], target: UUID?) {
        guard let target, var index = offers.firstIndex(where: { $0.id == target }) else { return }
        included.insert(target)
        while let parent = offers[index].value.baselineId,
            let prior = offers[..<index].lastIndex(where: { $0.id == parent })
        {
            if difference == nil, let why = Self.compare(offers[prior].value.terms, offers[index].value.terms) {
                difference = why
                boundary = "Between offers #\(prior + 1) and #\(index + 1) · \(why.rawValue)"
            }
            if difference == nil { included.insert(parent) } else { earlier.insert(parent) }
            index = prior
        }
    }

    /// Similar spellings help to flag possible duplicates. Attaching a
    /// receipt requires much closer agreement, even along an explicit link.
    static func compare(_ before: MoveTerms, _ after: MoveTerms) -> Difference? {
        guard RegistrationComparison.sameName(before.vendor, after.vendor) else { return .name }
        guard before.role == after.role else { return .role }
        guard [.broker, .carrier].contains(after.role) else { return .missing }
        switch (before.carrier, after.carrier) {
        case (nil, nil) where after.role == .broker: return .missing
        case (nil, nil): break
        case (let a?, let b?) where RegistrationComparison.sameName(a, b): break
        default: return .carrier
        }
        guard let first = before.identifier, let second = after.identifier else { return .missing }
        return RegistrationComparison.sameReference(first, second) ? nil : .number
    }
}

public struct ReceiptSummary: Sendable, Hashable {
    public let count: Int
    public let included: Int
    public let held: Int
    public let warning: String?
    public let linkedCents: Int
    private let labels: [UUID: String]

    public init(_ board: MoveBoard, for target: UUID?) {
        let trail = BillingTrail(board.offers, target: target)
        let selection = board.offers.firstIndex { $0.id == target }.map { "#\($0 + 1)" }
        let ids = Set(board.offers.map(\.id))
        var labels = [UUID: String]()
        var included = 0
        var held = 0
        var net = 0
        for receipt in board.charges where [.payment, .refund].contains(receipt.value.kind) {
            guard let id = receipt.value.offerId, ids.contains(id) else {
                labels[receipt.id] = "Separate · No linked offer."
                continue
            }
            guard let selection else {
                labels[receipt.id] = "No offer selected for comparison."
                continue
            }
            if trail.included.contains(id) {
                included += 1
                net += (receipt.value.kind == .refund ? -1 : 1) * receipt.value.amount.amountCents
                labels[receipt.id] =
                    id == target
                    ? "Included · On offer \(selection)." : "Included · Earlier terms for offer \(selection)."
            } else if trail.earlier.contains(id), let boundary = trail.boundary {
                held += 1
                labels[receipt.id] = "Left out of offer \(selection). " + boundary
            } else {
                labels[receipt.id] = "Separate · Another offer."
            }
        }
        self.labels = labels
        count = labels.count
        self.included = included
        self.held = held
        linkedCents = net
        if held > 0, let boundary = trail.boundary {
            let subject = held == 1 ? "One earlier receipt was left out." : "\(held) earlier receipts were left out."
            warning = "\(subject) \(boundary) Confirm credits with the independent office before paying again."
        } else {
            warning = nil
        }
    }

    public func explanation(_ charge: Charge) -> String? { labels[charge.id] }
    public var net: String { included > 0 ? MoveMoney.usd(linkedCents) : "No linked payments or refunds" }
}

/// The confirmation screen can explain a prospective change before it
/// exists as an event. Keep only the relevant payment IDs and figures in
/// this short-lived review. A new credit on this chain asks for a recheck.
public struct ReceiptPreview: Equatable, Sendable {
    private let ids: Set<UUID>
    public let warning: String?
    public let included: String?

    init?(_ board: MoveBoard, revising baseline: Offer?, to proposed: MoveTerms) {
        guard let baseline else { return nil }
        let path = BillingTrail(board.offers, target: baseline.id)
        let reason = BillingTrail.compare(baseline.value.terms, proposed)
        var ids = Set<UUID>()
        var kept = 0
        var held = 0
        var net = 0
        for row in board.charges where [.payment, .refund].contains(row.value.kind) {
            guard let id = row.value.offerId else { continue }
            if path.earlier.contains(id) || (reason != nil && path.included.contains(id)) {
                held += 1
            } else if path.included.contains(id) {
                kept += 1
                net += (row.value.kind == .refund ? -1 : 1) * row.value.amount.amountCents
            } else {
                continue
            }
            ids.insert(row.id)
        }
        guard !ids.isEmpty else { return nil }
        self.ids = ids
        if held > 0, let why = reason ?? path.difference {
            let subject = held == 1 ? "One earlier receipt" : "\(held) earlier receipts"
            warning =
                "\(subject) would stay separate from this version. \(why.rawValue) Confirm any credits before paying again."
        } else {
            warning = nil
        }
        included =
            kept > 0
            ? "Earlier receipts on this version · \(kept) · \(MoveMoney.usd(net)) net. Check each credit." : nil
    }
}
