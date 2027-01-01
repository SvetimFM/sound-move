import Foundation
import HomerContracts

extension VendorRegistration {
    public var savedDate: String { String(checkedAt.ISO8601Format().prefix(10)) + " UTC" }
}

public struct RegistryAssessment: Sendable, Equatable {
    public let text: String
    /// Review of the returned identity and carrier role. A separate service-specific check is always needed.
    public let needsReview: Bool
    public let registration: VendorRegistration?

    public init(route: MoveRoute, document: DocumentProjection, now: Date) {
        let result = Self.assess(route: route, document: document, now: now)
        if route == .interstate, let record = document.vendorRegistration {
            text = "Lookup · \(record.savedDate). " + result.0
        } else { text = result.0 }
        registration = result.1
        needsReview = result.1?.authorities.contains { ($0.kind == .carrierCommon || $0.kind == .carrierContract) && $0.status == .active } != true
    }

    private static func assess(route: MoveRoute, document: DocumentProjection, now: Date) -> (String, VendorRegistration?) {
        guard route == .interstate else { return (route.title, nil) }
        guard let raw = document.quoteExtraction, let r = document.vendorRegistration else {
            return ("FMCSA check outstanding", nil)
        }
        guard r.source.isFederal else { return ("Check the source and the official record.", nil) }
        let quote = EffectiveQuoteExtraction.compute(extraction: raw, confirmedFacts: document.confirmedFacts, baseVerifiedFactPaths: []).extraction
        guard matchesIdentifiers(quote, r) else { return ("Check the USDOT and MC numbers against the original quote.", nil) }
        guard let name = quote.vendor.name?.value, [r.legalName, r.dbaName].compactMap({ $0 }).contains(where: { same($0, name) }) else {
            return ("The name needs checking against the FMCSA record for \(r.legalName).", nil)
        }
        // Product freshness threshold, not a legal deadline. Reject future-dated confirmations.
        guard (0...30 * 86_400).contains(now.timeIntervalSince(r.checkedAt)) else { return ("Recheck the dated FMCSA record.", nil) }
        guard r.allowedToOperate, r.operatingStatus == .active, r.outOfServiceOn == nil else {
            return ("FMCSA record raises an operating status concern. Check directly.", nil)
        }
        switch QuoteAnalysisWiring.resolveVendorRole(quote: quote, registration: r) {
        case .carrier:
            guard r.householdGoods == true else { return ("Household goods authority needs a separate check.", nil) }
            return ("FMCSA lists a carrier and household goods cargo. Check household goods authority separately and confirm who will take custody.", r)
        case .broker: return ("Broker listing. Check household goods brokerage authority and the actual carrier separately.", r)
        case .staysReviewItem: return ("Carrier and broker roles need review. Confirm the actual carrier.", nil)
        }
    }

    static func same(_ a: String, _ b: String) -> Bool {
        func normalize(_ string: String) -> String {
            string.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
        }
        return !normalize(a).isEmpty && normalize(a) == normalize(b)
    }

    static func matchesIdentifiers(_ q: QuoteExtraction, _ r: VendorRegistration) -> Bool {
        let dot = q.vendor.usdot?.value, mc = q.vendor.mcNumber?.value
        return (dot != nil || mc != nil) && (dot == nil || dot == r.usdot) && (mc.map(r.mcNumbers.contains) ?? true)
    }
}

public extension DateWindow {
    var human: String { HumanDateFormatting.humanDateRange(from: earliestOn, to: latestOn) }

    /// Keep years visible when reviewing a portable record from any point in time.
    func dates(showYear: Bool) -> String {
        guard showYear else { return human }
        return earliestOn == latestOn ? earliestOn.description : "\(earliestOn) – \(latestOn)"
    }
}

public struct TermChange: Identifiable, Hashable, Sendable {
    public var id: String { field }
    public let field: String
    public let before: String
    public let after: String
}

public extension MoveTerms {
    var needsSeparateCarrierCheck: Bool {
        guard let carrier else { return false }
        return role != .carrier || !RegistrationComparison.sameName(vendor, carrier)
    }

    /// File compatibility only. Older portable editions allowed a personal
    /// note with an untyped ID or no carrier number on the paperwork. Such
    /// claims never satisfy a new decision. Use RegistrationComparison there.
    func acceptsHistoricalNote(name: String?, number: String?, subject: MoverCheckRecordedSubject) -> Bool {
        guard let name, let number, number.contains(where: { $0.isNumber }),
              let expected = subject == .carrier ? carrier : vendor,
              RegistryAssessment.same(name, expected) || RegistrationComparison.sameName(name, expected)
        else { return false }
        if subject == .carrier { return true }
        return identifier.map { RegistryAssessment.same($0, number) } ?? true
    }

    /// Prefill a *review form*. A correction we cannot interpret safely must not revert to a machine guess.
    static func from(_ document: DocumentProjection) -> MoveTerms? {
        guard let q = document.reviewedExtraction?.extraction else { return nil }
        return MoveTerms(
            vendor: q.vendor.name?.value ?? "", role: q.vendor.role.value, carrier: nil,
            identifier: q.vendor.usdot.map { "USDOT " + $0.value } ?? q.vendor.mcNumber.map { "MC " + $0.value },
            quoteType: q.quoteType.value, total: q.total?.value, deposit: q.deposit?.value,
            pickup: q.pickupWindow?.value, delivery: q.deliveryWindow?.value,
            valuation: q.valuation.value, cancellationOn: nil, terms: q.cancellationTerms?.value,
            written: true, surveyed: false, cashOnly: false, blankFields: false
        )
    }

    var fields: [(String, String)] { fields(showYear: false) }

    func fields(showYear: Bool) -> [(String, String)] {
        [
            ("Company", vendor), ("Role", role.labelText), ("Carrier", carrier ?? "Not named"),
            ("Registration", identifier ?? "Not stated"), ("Total", MoveMoney.display(total)),
            ("Estimate", quoteType.labelText), ("Deposit", MoveMoney.display(deposit)),
            ("Pickup", pickup?.dates(showYear: showYear) ?? "Not stated"),
            ("Delivery", delivery?.dates(showYear: showYear) ?? "Not stated"),
            ("Valuation", valuation.labelText), ("Cancel by", cancellationOn.map { showYear ? $0.description : $0.human } ?? "Not stated"),
            ("Other terms", terms ?? "Not stated"), ("Written estimate", written ? "Yes" : "Unconfirmed"),
            ("Survey", surveyed ? "Yes" : "Unconfirmed"), ("Cash only", cashOnly ? "Yes" : "Not flagged"),
            ("Blank fields", blankFields ? "Yes" : "Not flagged")
        ]
    }

    func changes(from previous: MoveTerms, priorSize: ShipmentReading? = nil,
                 updatedSize: ShipmentReading? = nil) -> [TermChange] {
        let previousValues = previous.fields(showYear: true)
        var result: [TermChange] = zip(previousValues, fields(showYear: true)).compactMap { old, new in
            if old.1 != new.1 { return TermChange(field: new.0, before: old.1, after: new.1) }
            // Compare typed facts even when an unavailable value and the
            // characters typed by a person have the same display label.
            if let key = OfferField(rawValue: new.0), !key.matches(self, previous) {
                func mark(_ raw: String?) -> String { raw.map { "“" + $0 + "”" } ?? "No entry" }
                switch key {
                case .terms: return TermChange(field: new.0, before: mark(previous.terms), after: mark(terms))
                case .identifier: return TermChange(field: new.0, before: mark(previous.identifier), after: mark(identifier))
                case .carrier: return TermChange(field: new.0, before: mark(previous.carrier), after: mark(carrier))
                default: break
                }
            }
            // Two windows can have the same dates with different flexibility.
            func civil(_ window: DateWindow?) -> String {
                guard let window else { return "Not stated" }
                return window.earliestOn.description + " – " + window.latestOn.description + " · " + window.flexibility.rawValue
            }
            switch new.0 {
            case "Pickup" where pickup != previous.pickup:
                return TermChange(field: new.0, before: civil(previous.pickup), after: civil(pickup))
            case "Delivery" where delivery != previous.delivery:
                return TermChange(field: new.0, before: civil(previous.delivery), after: civil(delivery))
            case "Cancel by" where cancellationOn != previous.cancellationOn:
                return TermChange(field: new.0, before: previous.cancellationOn?.description ?? "Not stated", after: cancellationOn?.description ?? "Not stated")
            default: return nil
            }
        }
        if priorSize != updatedSize {
            result.append(.init(field: "Shipment size", before: priorSize?.label ?? "Not stated", after: updatedSize?.label ?? "Not stated"))
        }
        return result
    }
}

public extension CalendarDate {
    var human: String { HumanDateFormatting.humanDateRange(from: self, to: self) }
    func shifted(_ days: Int) -> CalendarDate { CalendarDateMath.addingDays(days, to: self) }
    static func civil(_ date: Date, zone: TimeZone = .current) -> CalendarDate {
        let parts = Calendar(identifier: .gregorian).dateComponents(in: zone, from: date)
        return .init(year: parts.year!, month: parts.month!, day: parts.day!)
    }
    func noon(zone: TimeZone = .current) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(from: .init(year: year, month: month, day: day, hour: 12)) ?? Date.distantPast
    }
}

public extension VendorRole {
    var labelText: String {
        switch self { case .broker: "Broker"; case .carrier: "Carrier"; default: "Unknown" }
    }
}
public extension ValuationType {
    var labelText: String {
        switch self {
        case .releasedValue: "Released value"
        case .fullValue: "Full value"
        case .other: "Other"
        default: "Unknown"
        }
    }
}
public extension QuoteType {
    var labelText: String {
        switch self {
        case .binding: "Binding"
        case .bindingNotToExceed: "Binding, not to exceed"
        case .nonbinding: "Nonbinding"
        case .hourly: "Hourly"
        default: "Unknown"
        }
    }
}

public struct OfferReview: Hashable, Sendable {
    public let findings: [String]
    public let alert: CompanyAlert?
    public let questions: String
    public let changes: [TermChange]
    public let checkLabel: String
    public let carrierCheckLabel: String?

    public init(board: MoveBoard, offer: Offer, now: Date) {
        let terms = offer.value.terms
        let baseline = board.offers.first { $0.id == offer.value.baselineId }
        let scope = ScopeReview(board, offer: offer)
        changes = (baseline.map { terms.changes(from: $0.value.terms, priorSize: board.reading(for: $0.id), updatedSize: board.reading(for: offer.id)) } ?? []) + scope.changes
        let handoff = HandoffCheck(board: board, offer: offer, now: now)
        alert = handoff.alerts.first
        checkLabel = handoff.parties[0].label
        carrierCheckLabel = handoff.parties.dropFirst().first?.label
        var findings: [String] = []
        var requests: [String] = []
        func flag(_ finding: String, _ request: String) {
            findings.append(finding)
            requests.append(request)
        }
        findings += handoff.concerns
        findings += handoff.parties.flatMap { party in party.gaps.map { party.name + " · " + $0 } }
        if !handoff.concerns.isEmpty {
            requests.append("Please explain any differences with the official registration and confirm in writing who is authorized to collect payment.")
        }
        if !handoff.gaps.isEmpty {
            requests.append("Please confirm the legal name, registration number and phone for each company involved.")
        }
        if terms.identifier == nil {
            flag("No registration number on the offer.", "Please add the applicable permit or registration to the written offer.")
        }
        if terms.needsSeparateCarrierCheck && terms.role == .carrier {
            flag("Two companies are named for transport.", "Please confirm who will take custody and why the named carrier differs from your company.")
        }
        if terms.blankFields { flag("Review the blanks before signing.", "Please send a complete copy and identify what remains blank and why.") }
        if terms.cashOnly { flag("Confirm the cash-only request independently.", "What other payment methods do you accept, and how will I get a receipt?") }
        if terms.role != .carrier && terms.carrier == nil {
            flag(terms.role == .broker ? "A broker arranged the offer. Check the carrier separately." : "The company's role is unclear.",
                 "Who will physically transport my goods? Please send the carrier's legal name, registration and contact details.")
        }
        if terms.role == .unknown && terms.carrier != nil {
            flag("Clarify the company’s role.", "Are you acting as a broker or a carrier?")
        }
        if terms.role == .broker && terms.carrier != nil {
            requests.append("Please confirm who will physically transport my goods and notify me in writing before changing carriers.")
        }
        findings += scope.findings
        requests += scope.questions
        if !terms.written || terms.total == nil || !terms.surveyed {
            flag("Confirm the inventory, total and services in writing.", "Please send a written estimate based on a survey, including the full inventory, stairs, long carries, shuttles and packing fees.")
        }
        if [.nonbinding,.hourly,.unknown].contains(terms.quoteType) {
            flag("The price may change.", "What determines the final charge and how will you document and approve any increase?")
        }
        if let deposit = terms.deposit, deposit.amountCents > 0 {
            flag("Confirm the \(MoveMoney.display(deposit)) deposit and refund terms.", "When does the deposit become nonrefundable? How will it be credited?")
        }
        if terms.deposit == nil { flag("Deposit amount unknown.", "Is a deposit required? If so, how much, when and on what refund terms?") }
        if let total = terms.total, let deposit = terms.deposit, deposit.amountCents > total.amountCents {
            flag("The deposit exceeds the stated total.", "Why is the deposit larger than the total?")
        }
        if terms.cancellationOn == nil {
            flag("Confirm the cancellation deadline.", "Please confirm the deadline for changes or cancellation and any fees.")
        }
        if terms.valuation != .fullValue { flag("Review protection for loss and damage.", "Please confirm the valuation options, limits, exclusions and claims process.") }
        if terms.delivery == nil || terms.pickup == nil { flag("Confirm both service windows.", "What are the earliest and latest pickup and delivery dates?") }
        if offer.value.baselineId != nil && baseline == nil { findings.append("The original offer is no longer available for comparison.") }
        if !changes.isEmpty { requests.insert("Please explain the changes to \(changes.map(\.field).joined(separator: ", ")) and send revised terms in writing.", at: 0) }
        if requests.isEmpty { requests.append("Please confirm the attached terms and the actual carrier in writing before I commit.") }
        self.findings = findings
        questions = "Hello,\n\nBefore I commit, could you confirm the following in writing?\n\n" + requests.map { "• " + $0 }.joined(separator: "\n") + "\n\nThank you."
    }
}

public extension MoveOfferRecordedKind {
    var label: String {
        switch self {
        case .estimate: "Estimate"
        case .proposed: "Proposed change"
        case .agreed: "Agreed terms"
        default: "Offer"
        }
    }
}

public extension MoveBoard {
    func selection(_ offer: Offer) -> MoveAction {
        .plan(.professional, plan?.packing ?? .household, plan?.priority ?? .cost, offer: offer.id)
    }
}
