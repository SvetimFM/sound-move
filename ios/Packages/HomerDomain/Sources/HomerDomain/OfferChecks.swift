import Foundation
import HomerContracts

/// Discrepancies belong to one offer and one party. Newer information can
/// require another look, but the ordering of two offline writes by itself
/// cannot make a denial disappear.
struct OfferChecks: Sendable, Equatable {
    typealias Check = MoveRecord<MoverCheckRecorded>
    let history: [UUID]
    let open: [UUID]
    let concerns: [String]
    let fromGuide: Bool
    private let active: [UUID: [CompanyDiscrepancy]]
    let closed: [UUID: Int]

    var findings: [(UUID, CompanyDiscrepancy)] {
        open.reversed().flatMap { id in (active[id] ?? []).map { (id, $0) } }
    }

    init(_ board: MoveBoard, _ offer: Offer, subject: MoverCheckRecordedSubject) {
        let terms = offer.value.terms
        let role = terms.role(of: subject)
        let rows = (board.offerChecks[offer.id] ?? []).filter { $0.value.subject == subject }
        history = rows.map(\.id)
        var active: [UUID: [CompanyDiscrepancy]] = [:]
        var closed: [UUID: Int] = [:]
        for row in rows {
            let value = row.value
            var reasons = value.inquiry?.differences(role) ?? []
            if value.carrierNumberMatched == false { reasons.append(.carrierNumber) }
            if reasons.isEmpty && value.result == .discrepancy {
                reasons = [subject == .carrier ? .carrier : .company]
            }
            if !reasons.isEmpty {
                active[row.id] = reasons
                continue
            }
            // Validate at replay too. A buggy client, an imported annotation
            // or a check on another route is not an independent resolution.
            if let targets = value.resolvedCheckIds, !row.fromGuide, value.source == board.route.source,
               Self.complete(terms, subject: subject, route: board.route, inquiry: value.inquiry,
                             result: value.result, name: value.registeredName, number: value.registration,
                             carrierNumberMatched: value.carrierNumberMatched) {
                for id in targets where active.removeValue(forKey: id) != nil {
                    closed[row.id, default: 0] += 1
                }
            }
        }
        self.active = active
        self.closed = closed
        open = history.filter { active[$0] != nil }
        fromGuide = rows.contains { active[$0.id] != nil && $0.fromGuide }
        var seen = Set<CompanyDiscrepancy>()
        concerns = open.reversed().flatMap { active[$0] ?? [] }
            .filter { seen.insert($0).inserted }.sorted { $0.rawValue < $1.rawValue }.map(\.detail)
    }

    static func complete(_ terms: MoveTerms, subject: MoverCheckRecordedSubject, route: MoveRoute,
                         inquiry: CompanyInquiry?, result: MoverCheckRecordedResult, name: String?, number: String?,
                         carrierNumberMatched: Bool?) -> Bool {
        guard let inquiry, result == .matched, inquiry.callback == .confirmed, inquiry.phone == .same,
              RegistrationComparison.issue(terms, subject: subject, route: route, name: name, number: number,
                                           carrierNumberMatched: carrierNumberMatched) == nil else { return false }
        let role = terms.role(of: subject)
        return inquiry.concerns(role: role).isEmpty && inquiry.missing(role: role, route: route).isEmpty
    }
}

extension MoveBoard {
    /// An older file may have separately checked a carrier even when the
    /// same name appears on both lines. Keep access to that call history.
    public func reviewsCarrier(_ offer: Offer) -> Bool {
        offer.value.terms.needsSeparateCarrierCheck ||
            (offer.value.terms.carrier != nil && carrierChecks[offer.id] != nil)
    }

    /// Findings on a previous version stay labeled with the company named
    /// there, even after a carrier substitution. Never promote a past match.
    func reportOnOffer(_ offer: Offer) -> [String] {
        let terms = offer.value.terms
        var result = OfferChecks(self, offer, subject: .company).concerns.map { terms.vendor + " · " + $0 }
        if let carrier = terms.carrier, reviewsCarrier(offer) {
            result += OfferChecks(self, offer, subject: .carrier).concerns.map { carrier + " · " + $0 }
        }
        return result
    }

    func linkedOfferHistory(_ lead: Prospect) -> Set<UUID> {
        let ids = relatedOffers(lead)
        return ids.union(ids.flatMap { offerChecks[$0]?.map(\.id) ?? [] })
    }

    private func relatedOffers(_ lead: Prospect) -> Set<UUID> {
        guard !lead.offerIDs.isEmpty else { return [] }
        var included: Set<UUID> = []
        for offer in offers {
            let all = offerAncestors(offer)
            if !all.isDisjoint(with: lead.offerIDs) { included.formUnion(all) }
        }
        return included
    }

    /// Private pre-contact prompts. Never put these strings into a request,
    /// a request fingerprint, a calendar entry or a PDF for the mover.
    public func outreachConcerns(_ lead: Prospect, now: Date) -> [String] {
        let ids = relatedOffers(lead)
        var seen = Set<String>()
        var alerts: [String] = []
        for offer in offers.reversed() where ids.contains(offer.id) {
            alerts += reportOnOffer(offer).map { "Linked offer · " + $0 }
            if prospects(for: offer).contains(where: { $0.id == lead.id }) {
                let differences = prospectWarnings(offer, now: now, includeLeadChecks: false).concerns
                alerts += differences.map { offer.value.terms.vendor + " · " + $0 }
            }
        }
        alerts += LeadAssessment(lead, route: route, now: now).concerns
        return alerts.filter { seen.insert($0).inserted }
    }
}
