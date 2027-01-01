import Foundation
import HomerContracts

/// The two phone numbers live only in a form. Keep the comparison result in
/// the ledger. A match does not establish who placed an incoming call.
public extension CompanyInquiry {
    static func comparePhone(_ offered: String, _ independent: String) -> CompanyInquiryPhone {
        guard let a = QuickMoverCheck.normalized(.phone, offered), !a.isEmpty,
              let b = QuickMoverCheck.normalized(.phone, independent), !b.isEmpty else { return .unknown }
        return a == b ? .same : .different
    }

    static func phonePrompt(_ offered: String, _ independent: String) -> String? {
        let first = !offered.utf8.allSatisfy { $0 == 32 }
        let other = !independent.utf8.allSatisfy { $0 == 32 }
        if !first && !other { return nil }
        if first && (QuickMoverCheck.normalized(.phone, offered) ?? "").isEmpty {
            return "Check the phone on the offer. Use ten US digits without an extension, or clear both phone fields."
        }
        if other && (QuickMoverCheck.normalized(.phone, independent) ?? "").isEmpty {
            return "Check the independent number. Use ten US digits without an extension, or clear both phone fields."
        }
        if !first { return "Enter the phone on the offer or clear the independent number to skip this comparison." }
        if !other { return "Enter the independent number or clear the phone on the offer to skip this comparison." }
        return nil
    }

    var summary: String {
        [authority.label, phone.label, callback.label].joined(separator: " · ")
    }

    func concerns(role: VendorRole) -> [String] {
        differences(role).map(\.detail)
    }

    func missing(role: VendorRole, route: MoveRoute) -> [String] {
        var gaps: [String] = []
        switch (authority, role, route) {
        case (.carrierActive, .carrier, .washington), (.carrierActive, .carrier, .interstate),
             (.brokerActive, .broker, .interstate): break
        case (.restricted, _, _): break
        default:
            gaps.append(route == .washington
                ? "Ask UTC about the household goods permit for this company and service."
                : "Check the current household goods authority for this role and route.")
        }
        if phone != .different && phone != .same { gaps.append("Compare the phone on the offer with a number you found independently.") }
        if callback != .confirmed && callback != .denied {
            gaps.append("Call the independently listed office to confirm this offer, the crew and who gets paid.")
        }
        return gaps
    }
}

public extension CompanyInquiryAuthority {
    var label: String {
        switch self {
        case .carrierActive: "Active for household goods transport"
        case .brokerActive: "Active for household goods brokerage"
        case .restricted: "Inactive or restricted"
        default: "Authority unclear"
        }
    }
}
public extension CompanyInquiryPhone {
    var label: String {
        switch self {
        case .same: "Same phone number"
        case .different: "Phone numbers differ"
        default: "Phone not compared"
        }
    }
}
public extension CompanyInquiryCallback {
    var label: String {
        switch self {
        case .confirmed: "Office confirmed offer and payee"
        case .denied: "Office disputed offer or payee"
        default: "No confirmation yet"
        }
    }
}

/// Editing a check should never silently associate a new route or supersede
/// an intervening correction. UI saves supply this with the reviewed answers.
public struct InquirySnapshot: Sendable, Equatable {
    let route: MoveRoute
    let previous: OfferChecks?
    public var concerns: [String] { previous?.concerns ?? [] }
    let party: MoverCheckRecordedSubject
    let offerID: UUID
    private let household: UUID
    private let move: UUID
    private let version: MoveOfferRecorded?
    private let routeVersion: RouteRevision
    public init(board: MoveBoard, id: UUID, subject: MoverCheckRecordedSubject) {
        household = board.move.householdId
        move = board.move.id
        route = board.route
        routeVersion = board.routeRevision
        let offer = board.offers.first { $0.id == id }
        version = offer?.value
        previous = offer.map { OfferChecks(board, $0, subject: subject) }
        party = subject
        offerID = id
    }
}

public extension MoveTerms {
    func role(of subject: MoverCheckRecordedSubject) -> VendorRole {
        subject == .carrier ? .carrier : role
    }

    func callScript(for subject: MoverCheckRecordedSubject) -> String {
        let company = (subject == .carrier ? carrier : vendor) ?? "your company"
        return "I received a moving offer in the name of \(company). Can you confirm the estimate number and who issued it? Who will take custody, which crew should I expect, and what legal name should be on the receipt? Please confirm any payee or account change in writing through your usual office."
    }
}

public struct CompanyReview: Equatable, Sendable {
    public let name: String
    public let label: String
    public let concerns: [String]
    public let gaps: [String]

    let alerts: [CompanyAlert]

    public init(board: MoveBoard, offer: Offer, subject: MoverCheckRecordedSubject, now: Date) {
        let t = offer.value.terms
        let role = t.role(of: subject)
        name = (subject == .company ? t.vendor : t.carrier) ?? "Carrier"
        let row = (subject == .company ? board.checks : board.carrierChecks)[offer.id]
        let inquiry = row?.value.inquiry
        let history = OfferChecks(board, offer, subject: subject)
        var concerns = history.concerns
        var alerts = history.alerts(offer, board: board, context: offer.id, subject: subject)
        let isCarrier = subject == .carrier
        let registrationIssue: String? = row.flatMap { entry in
            guard entry.value.result == .matched else { return nil }
            return RegistrationComparison.issue(t, subject: subject, route: board.route,
                name: entry.value.registeredName, number: entry.value.registration,
                carrierNumberMatched: entry.value.carrierNumberMatched)
        }
        let current = row.map {
            board.route != .unknown && (0...30 * 86_400).contains(now.timeIntervalSince($0.occurredAt)) &&
                $0.value.subject == subject && $0.value.source == board.route.source && !$0.fromGuide &&
                $0.value.result == .matched && registrationIssue == nil
        } ?? false
        var gaps: [String] = []
        if !isCarrier {
            let earlier = board.prospectWarnings(offer, now: now)
            concerns += earlier.concerns
            alerts += board.shortlistAlerts(offer, reasons: earlier.concerns)
            gaps += earlier.gaps
        }
        if !concerns.isEmpty {
            label = isCarrier ? "Carrier discrepancy · \(name)" : "You found a discrepancy"
            if row?.fromGuide == true || history.fromGuide {
                gaps.append("Recheck this imported note with the official source.")
            }
        } else if current, let row {
            let date = CalendarDate.civil(row.occurredAt).human
            label = isCarrier ? "You checked \(name) · \(date)" : "You recorded a match on name and number · \(date)"
        } else {
            if row?.fromGuide == true {
                label = "Recheck this imported note with the official source."
            } else if isCarrier {
                label = "Check the named carrier · \(name)"
            } else {
                label = row == nil ? "Not checked yet" : "Recheck the date, name and number"
            }
            gaps.append(isCarrier ? label : board.route.title + ". " + label.trimmingCharacters(in: CharacterSet(charactersIn: ".")) + ".")
        }
        if let registrationIssue { gaps.append(registrationIssue) }
        if let inquiry, current || !concerns.isEmpty {
            gaps += inquiry.missing(role: role, route: board.route)
        } else if current {
            gaps.append("Check the authority and call the independently listed office to confirm this offer and payee.")
        }
        self.alerts = alerts
        self.concerns = concerns
        self.gaps = gaps
    }
}

public struct HandoffCheck: Equatable, Sendable {
    public let parties: [CompanyReview]
    public let alerts: [CompanyAlert]
    public let concerns: [String]
    public let gaps: [String]

    public init(board: MoveBoard, offer: Offer, now: Date) {
        var parties = [CompanyReview(board: board, offer: offer, subject: .company, now: now)]
        if board.reviewsCarrier(offer) {
            parties.append(.init(board: board, offer: offer, subject: .carrier, now: now))
        }
        self.parties = parties
        alerts = (parties.flatMap(\.alerts) + board.earlierAlerts(offer)).sorted { $0.priority < $1.priority }
        var seen = Set<String>()
        concerns = alerts.map(\.summary).filter { seen.insert($0).inserted }
        var gaps = parties.flatMap { party in party.gaps.map { party.name + " · " + $0 } }
        if offer.value.terms.identifier == nil { gaps.append("Request the permit or registration on the written offer.") }
        if offer.value.terms.role != .carrier && offer.value.terms.carrier == nil {
            gaps.append("Get the actual carrier’s legal name and registration before handing over your belongings.")
        }
        if offer.value.terms.role == .carrier && offer.value.terms.needsSeparateCarrierCheck {
            gaps.append("Resolve why the paperwork names two different carriers.")
        }
        if offer.value.terms.role == .unknown { gaps.append("Clarify whether the company is a broker or a carrier.") }
        self.gaps = gaps
    }

    public var firstAction: String {
        concerns.first ?? gaps.first ?? "Confirm the crew and payee again if either changes. Ask for a receipt."
    }
}

/// An optional shortcut for reading one copied WA UTC company-detail row.
/// A search result or an account-level status is not a permit record. A pasted
/// line is only a hint and never establishes that it came from the registry.
public struct WashingtonPermitRow: Sendable, Equatable {
    public let permit: String
    public let authority: CompanyInquiryAuthority
    public let temporary: Bool
    public let status: String

    public init?(_ row: String) {
        guard let parsed = QuickMoverCheck.parsePermitRow(row), parsed.temporary == parsed.permit.hasPrefix("THG") else { return nil }
        permit = parsed.permit
        temporary = parsed.temporary
        status = parsed.status.rawValue.capitalized
        authority = parsed.active ? .carrierActive : .restricted
    }
}
