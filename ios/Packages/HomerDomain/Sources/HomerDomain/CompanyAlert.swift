import Foundation
import HomerContracts

/// Order the recorded findings, never words from the business name, proposal
/// or resident's notes. An unanswered call isn't a reported denial.
enum CompanyDiscrepancy: Int, Hashable, Sendable {
    case denied, restricted, phone, role, company, carrier, carrierNumber

    var detail: String {
        switch self {
        case .denied: "The office you called did not confirm the offer or payee."
        case .restricted: "You found inactive or restricted authority for this service."
        case .phone: "The offered phone differs from the independent listing."
        case .role: "The role you checked differs from the role on the offer."
        case .company: "Resolve the registry discrepancy before committing."
        case .carrierNumber: "The carrier’s written registration differs from the listing."
        case .carrier: "Resolve the carrier discrepancy before handing over your belongings."
        }
    }
}

extension CompanyInquiry {
    func differences(_ role: VendorRole) -> [CompanyDiscrepancy] {
        var reasons: [CompanyDiscrepancy] = []
        if callback == .denied { reasons.append(.denied) }
        if authority == .restricted { reasons.append(.restricted) }
        if phone == .different { reasons.append(.phone) }
        if (authority == .brokerActive && role == .carrier) || (authority == .carrierActive && role == .broker) {
            reasons.append(.role)
        }
        return reasons
    }
}

/// A local route to a finding. IDs refer to original records. No screen
/// number, phone, contact address, new saved state or external destination.
public struct CompanyAlert: Hashable, Sendable, Identifiable {
    public var id: Self { self }

    enum Source: Hashable, Sendable {
        case check(UUID, MoverCheckRecordedSubject, CompanyDiscrepancy)
        case shortlist(Set<UUID>, Set<UUID>)
    }
    let householdID: UUID
    let moveID: UUID
    public let contextID: UUID
    public let offerID: UUID
    public let name: String
    public let detail: String
    let source: Source

    public var earlier: Bool { contextID != offerID }
    public var checkID: UUID? {
        guard case .check(let id, _, _) = source else { return nil }
        return id
    }
    public var subject: MoverCheckRecordedSubject? {
        guard case .check(_, let subject, _) = source else { return nil }
        return subject
    }

    var priority: Int {
        guard case .check(_, _, let cause) = source else { return Int.max }
        return cause.rawValue
    }

    public var summary: String {
        let statement = name + " · " + detail
        return earlier ? "Earlier offer · " + statement : statement
    }

    public func action(in board: MoveBoard) -> String {
        let label =
            subject == nil ? "Compare shortlist" : subject == .carrier ? "Review carrier check" : "Review company check"
        guard let index = board.offers.firstIndex(where: { $0.id == offerID }) else { return label }
        return label + " · Offer #\(index + 1)"
    }

    public func contextLabel(in board: MoveBoard) -> String? {
        guard earlier, let index = board.offers.firstIndex(where: { $0.id == contextID }) else { return nil }
        return "From offer #\(index + 1)"
    }

    /// If the review changed underneath us never substitute a different
    /// version, the most recent phone call, or a same-name seller.
    public func evidence(in board: MoveBoard, now: Date) -> CompanyEvidence? {
        guard householdID == board.move.householdId, moveID == board.move.id,
            let context = board.offers.first(where: { $0.id == contextID }),
            let offer = board.offers.first(where: { $0.id == offerID }),
            HandoffCheck(board: board, offer: context, now: now).alerts.contains(self)
        else { return nil }
        switch source {
        case .check(let id, let subject, _):
            guard let row = board.offerChecks[offerID]?.first(where: { $0.id == id && $0.value.subject == subject })
            else { return nil }
            return CompanyEvidence(context: context, offer: offer, record: row, companies: [])
        case .shortlist:
            let companies = board.prospects(for: offer)
            guard !companies.isEmpty else { return nil }
            return CompanyEvidence(context: context, offer: offer, record: nil, companies: companies)
        }
    }
}

public struct CompanyEvidence: Sendable {
    public let context: Offer
    public let offer: Offer
    public let record: MoveRecord<MoverCheckRecorded>?
    public let companies: [Prospect]

    public var registry: String {
        switch record?.value.source {
        case .waUtc: "Washington UTC"
        case .fmcsa: "FMCSA"
        default: "Other source"
        }
    }
}

extension OfferChecks {
    func alerts(_ offer: Offer, board: MoveBoard, context: UUID, subject: MoverCheckRecordedSubject) -> [CompanyAlert] {
        let terms = offer.value.terms
        let name = subject == .carrier ? terms.carrier ?? "Carrier" : terms.vendor
        return findings.map { record, issue in
            CompanyAlert(
                householdID: board.move.householdId, moveID: board.move.id,
                contextID: context, offerID: offer.id, name: name, detail: issue.detail,
                source: .check(record, subject, issue))
        }
    }
}

extension MoveBoard {
    func shortlistAlerts(_ offer: Offer, reasons: [String]) -> [CompanyAlert] {
        guard !reasons.isEmpty else { return [] }
        let related = prospects(for: offer)
        let source = CompanyAlert.Source.shortlist(
            Set(related.map(\.id)),
            Set(related.flatMap { $0.currentProfiles.map(\.id) + $0.currentChecks.map(\.id) + $0.links.map(\.id) }))
        return reasons.map {
            CompanyAlert(
                householdID: move.householdId, moveID: move.id,
                contextID: offer.id, offerID: offer.id, name: offer.value.terms.vendor, detail: $0, source: source)
        }
    }

    func earlierAlerts(_ offer: Offer) -> [CompanyAlert] {
        guard offer.value.baselineId != nil else { return [] }
        let ids = offerAncestors(offer)
        return offers.reversed().filter { $0.id != offer.id && ids.contains($0.id) }.flatMap { row in
            var result = OfferChecks(self, row, subject: .company).alerts(
                row, board: self, context: offer.id, subject: .company)
            if reviewsCarrier(row) {
                result += OfferChecks(self, row, subject: .carrier).alerts(
                    row, board: self, context: offer.id, subject: .carrier)
            }
            return result
        }
    }
}
