import Foundation
import HomerContracts

extension MoveRoute {
    var forCheck: MoverLeadCheckedRoute {
        switch self {
        case .washington: .washington
        case .interstate: .interstate
        case .otherState: .otherState
        case .unknown: .unknown
        }
    }
}

public extension MoverLeadCheckedIdentity {
    var label: String {
        switch self {
        case .matches: "Name and public numbers match"
        case .different: "Name or number differs"
        default: "Identity still unclear"
        }
    }
}

public extension MoverLeadCheckedComplaints {
    var label: String {
        switch self {
        case .reviewed: "I reviewed complaint history"
        case .concern: "I have a complaint concern"
        default: "Still to check"
        }
    }
}

public extension MoverLeadCheckedService {
    static let manual: [Self] = [.unclear, .carrierConfirmed, .brokerConfirmed, .restricted]
    var label: String {
        switch self {
        case .carrierConfirmed: "I checked household goods carrier authority"
        case .brokerConfirmed: "I checked household goods broker authority"
        case .restricted: "Inactive or restricted"
        case .carrierListing: "Carrier listing"
        case .brokerListing: "Broker listing"
        case .dualListing: "Carrier and broker listings"
        default: "Authority unclear"
        }
    }
}

public extension MoverLeadCheckedPhone {
    var label: String { CompanyInquiryPhone(rawValue: rawValue).label }
    static func comparing(_ given: String, _ official: String) -> Self {
        .init(rawValue: CompanyInquiry.comparePhone(given, official).rawValue)
    }
}

public extension MoverLeadChecked {
    var summary: String {
        let evidence = method == .resident ? [phone.label, complaints.label] : ["Check household goods authority directly"]
        return ([identity.label, service.label] + evidence).joined(separator: " · ")
    }

    func fresh(_ now: Date) -> Bool { (0...30 * 86_400).contains(now.timeIntervalSince(checkedAt)) }

    func concerns(_ p: MoverProfile) -> [String] {
        var lines: [String] = []
        if service == .restricted { lines.append("An operating restriction or inactive status needs review.") }
        if identity == .different { lines.append("The public name or registration number differed.") }
        if phone == .different { lines.append("The offered phone differed from the number you found independently.") }
        if complaints == .concern { lines.append("You noted a concern with complaint history.") }
        if p.role == .carrier && [.brokerConfirmed, .brokerListing].contains(service) ||
            p.role == .broker && [.carrierConfirmed, .carrierListing].contains(service) {
            lines.append("The listed role differed from the one the company claimed.")
        }
        if cargo == .absent && (p.role == .carrier || service == .carrierListing || service == .dualListing) {
            lines.append("Household goods were absent from the cargo list. Check service authority directly.")
        }
        return lines
    }

    /// Only a personal review can close a previous question. A public API
    /// summary cannot attest to a caller, a contract, or the actual service.
    func complete(_ profile: MoverProfile) -> Bool {
        guard method == .resident, identity == .matches, phone == .same, complaints == .reviewed,
              cargo == .unknown else { return false }
        switch (route, profile.role, service) {
        case (.washington, .carrier, .carrierConfirmed): return profile.permit != nil
        case (.interstate, .carrier, .carrierConfirmed), (.interstate, .broker, .brokerConfirmed):
            return profile.usdot != nil || profile.mc != nil
        default: return false
        }
    }
}

public struct LeadAssessment: Sendable, Equatable {
    public let concerns: [String]
    public let gaps: [String]
    public let personalReview: Date?

    public init(_ p: Prospect, route: MoveRoute, now: Date) {
        var concerns: [String] = []
        var gaps = p.activeQuestions
        let checkMap = Dictionary(uniqueKeysWithValues: p.checks.map { ($0.id, $0.value) })
        let profiles = Dictionary(uniqueKeysWithValues: p.profiles.map { ($0.id, $0.value.profile) })
        var remaining = p.currentChecks.map(\.id)
        var seen = Set<UUID>()
        // Follow each unresolved branch, even if the latest check was a match.
        // Stop at a deliberate resolution of the earlier checks on THAT branch.
        while let id = remaining.popLast() {
            guard seen.insert(id).inserted, let check = checkMap[id] else { continue }
            if let details = profiles[check.profileId] {
                concerns += check.concerns(details)
                if check.profileId == p.version?.id && check.route == route.forCheck &&
                    check.addressesConcerns && check.complete(details) { continue }
            }
            remaining += check.previousIds
        }

        if route == .otherState || route == .unknown {
            gaps.append("This route needs guidance from the applicable state or transport office.")
        }
        if p.profile?.role == .labor {
            gaps.append("Check which work, insurance and charges are included. Confirm separately if anyone will transport the load.")
        } else {
            if p.profile?.offeredIdentifier(route) == nil {
                gaps.append(route == .washington ? "Get the household goods permit number." : "Get the registration for this service and route.")
            }
            if p.profile?.role == .both || p.profile?.role == .unknown {
                gaps.append("Ask who transports this shipment and who only arranges it.")
            }
        }
        var personal: Date?
        if let profile = p.profile, p.currentChecks.count == 1, let check = p.currentChecks.first?.value {
            if check.route != route.forCheck || check.profileId != p.version?.id {
                gaps.append("Recheck after the route or company details changed.")
            } else if !check.fresh(now) {
                gaps.append("Recheck this date. Homer asks for a fresh review after 30 days or for a future date.")
            } else if check.method == .federalLookup {
                gaps.append("Check household goods authority, role, phone and complaints directly with the official source.")
            } else if !check.complete(profile) {
                if check.identity == .unclear { gaps.append("Compare the company name and all the public numbers.") }
                if check.service == .unclear || (route == .washington && check.service != .carrierConfirmed) {
                    gaps.append(route.title + ". Confirm household goods service for this role.")
                }
                if check.phone == .unknown { gaps.append("Find an independent office number and compare it.") }
                if check.complaints == .unknown { gaps.append("Ask the regulator about complaint history.") }
            } else if concerns.isEmpty { personal = check.checkedAt }
        } else if p.currentChecks.isEmpty && p.profile?.role != .labor {
            gaps.append(route.title + ". Start with the official record.")
        }
        var unique = Set<String>()
        self.concerns = concerns.filter { unique.insert($0).inserted }
        self.gaps = gaps.filter { unique.insert($0).inserted }
        personalReview = personal
    }
}

/// No addresses, move or device identifiers, names, phone numbers or terms
/// in the lookup body. Inspect all identifiers again when the result returns.
public struct FederalQuery: Sendable, Equatable {
    public let id = UUID()
    public let snapshot: LeadSnapshot
    public let input: FmcsaLookupInput
    public let label: String

    public init(_ board: MoveBoard, _ lead: Prospect, useMC: Bool = false) throws {
        let snapshot = LeadSnapshot(board, lead)
        guard snapshot.matches(board), board.route == .interstate,
              let profile = lead.profile, profile.role != .labor else { throw ProspectError.source }
        self.snapshot = snapshot
        if let dot = profile.usdot, !useMC {
            input = .init(usdot: dot, mcNumber: nil)
            label = "USDOT " + dot
        } else if let mc = profile.mc {
            input = .init(usdot: nil, mcNumber: mc)
            label = "MC " + mc
        } else { throw ProspectError.identifier }
        try input.validate()
    }

    public func response(_ r: VendorRegistration, on board: MoveBoard, now: Date) throws -> FederalResult {
        let lead = try snapshot.reviewed(board)
        guard let profile = lead.profile, r.source.isFederal, (try? r.validate()) != nil,
              Set(r.authorities.map(\.kind)) == Set(VendorRegistrationAuthorityKind.allKnown)
        else { throw ProspectError.lookup }
        // Both the legal and trading names supplied by a prospect matter.
        let names = [r.legalName, r.dbaName].compactMap { $0 }
        let identifiers = (profile.usdot == nil || profile.usdot == r.usdot) &&
            (profile.mc.map(r.mcNumbers.contains) ?? true)
        let match = profile.names.allSatisfy { a in names.contains { RegistryAssessment.same(a, $0) } }
        let active = Set(r.authorities.filter { $0.status == .active }.map(\.kind))
        let carrier = active.contains(.carrierCommon) || active.contains(.carrierContract)
        let broker = active.contains(.broker)
        let service: MoverLeadCheckedService
        var alerts: [String] = []
        if r.operatingStatus == .outOfService || r.outOfServiceOn != nil {
            alerts.append("Out-of-service record. Stop and contact FMCSA before going further.")
            service = .restricted
        } else if !r.allowedToOperate || r.operatingStatus != .active {
            alerts.append("FMCSA reports an operating restriction. Check directly before proceeding.")
            service = .restricted
        } else if carrier && broker {
            service = .dualListing
            alerts.append("Two roles are listed. Check which applies and who will take custody.")
        } else if carrier {
            service = .carrierListing
        } else if broker {
            service = .brokerListing
        } else if r.authorities.contains(where: { $0.status == .unknown || $0.status == .pending }) {
            alerts.append("The record doesn't establish an active role. Check directly.")
            service = .unclear
        } else {
            alerts.append("No active carrier or broker authority in this record. Check directly.")
            service = .restricted
        }
        guard (0...30 * 86_400).contains(now.timeIntervalSince(r.checkedAt)) else { throw ProspectError.expired }
        if !identifiers { alerts.append("A USDOT or MC number differs. Check all the numbers on the original record.") }
        if !match { alerts.append("The name or DBA differs. Confirm the identity independently.") }
        if profile.role == .carrier && service == .brokerListing || profile.role == .broker && service == .carrierListing {
            alerts.append("The role doesn't match the company's claim.")
        }
        if r.householdGoods != true && (carrier || profile.role == .carrier) {
            alerts.append(r.householdGoods == false ? "Household goods are absent from the cargo list." : "Cargo information is unavailable.")
        }
        var details = names.compactMap { name -> String? in
            var company = BusinessFields()
            company.name = name
            return try? company.profile().name
        }
        details += ["USDOT " + r.usdot] + r.mcNumbers.map { "MC " + $0 }
        details += [service.label, r.householdGoods == true ? "Household goods listed as cargo" : "Household goods cargo unconfirmed"]
        // Never reuse a returned string as a URL or as a profile edit.
        if let rating = r.safetyRating, ["conditional", "unsatisfactory"].contains(rating.lowercased()) {
            alerts.append("Check the safety rating directly with FMCSA.")
        }
        return FederalResult(query: self, date: r.checkedAt, alerts: alerts, details: details,
            identity: identifiers && match ? .matches : .different, service: service,
            cargo: r.householdGoods.map { $0 ? .listed : .absent } ?? .unknown)
    }
}

public struct FederalResult: Sendable, Equatable {
    public let query: FederalQuery
    public let date: Date
    public let alerts: [String]
    public let details: [String]
    let identity: MoverLeadCheckedIdentity
    let service: MoverLeadCheckedService
    let cargo: MoverLeadCheckedCargo
    public var review: LeadCheckReview { LeadCheckReview(self) }
}

public struct LeadCheckReview: Sendable {
    public let snapshot: LeadSnapshot
    public var identity = MoverLeadCheckedIdentity.unclear
    public var service = MoverLeadCheckedService.unclear
    public var phone = MoverLeadCheckedPhone.unknown
    public var complaints = MoverLeadCheckedComplaints.unknown
    public var addressesConcerns = false
    public var confirmed = false
    private let lookup: FederalResult?

    public var canCompareID: Bool {
        snapshot.version?.value.profile.offeredIdentifier(snapshot.route) != nil
    }

    public var serviceChoices: [MoverLeadCheckedService] {
        if canCompareID, snapshot.version?.value.profile.role != .labor {
            if snapshot.route == .interstate { return MoverLeadCheckedService.manual }
            if snapshot.route == .washington { return [.unclear, .carrierConfirmed, .restricted] }
        }
        return [.unclear, .restricted]
    }

    public init(_ board: MoveBoard, _ lead: Prospect) {
        snapshot = .init(board, lead)
        lookup = nil
    }

    fileprivate init(_ result: FederalResult) {
        snapshot = result.query.snapshot
        lookup = result
    }

    func reviewed(_ board: MoveBoard, context: CommandContext, sources: inout [Provenance]) throws -> MoverLeadChecked {
        let lead = try snapshot.reviewed(board)
        guard let v = lead.version, confirmed else { throw ProspectError.confirm }
        let date = lookup?.date ?? context.occurredAt
        let profile = v.value.profile
        let check = MoverLeadChecked(type: "mover.lead_checked", moveId: snapshot.moveID, leadId: snapshot.id,
            profileId: v.id, previousIds: lead.currentChecks.map(\.id), route: board.route.forCheck, checkedAt: date,
            method: lookup == nil ? .resident : .federalLookup, identity: lookup?.identity ?? identity,
            service: lookup?.service ?? service, cargo: lookup?.cargo ?? .unknown,
            phone: lookup == nil ? phone : .unknown, complaints: lookup == nil ? complaints : .unknown,
            addressesConcerns: lookup == nil && addressesConcerns)
        if let lookup {
            guard check.fresh(context.occurredAt) else { throw ProspectError.expired }
            sources.append(.init(source: .init(kind: .externalApi, id: lookup.query.id.uuidString, locator: nil),
                extractor: .init(kind: .rule, task: "fmcsa_lead", taskVersion: "1", model: nil, promptVersion: nil, runId: nil),
                confidence: nil))
        } else {
            guard MoverLeadCheckedService.manual.contains(service), identity != .unclear || service != .unclear ||
                    phone != .unknown || complaints != .unknown else { throw ProspectError.confirm }
            if identity == .matches {
                guard board.route == .washington || board.route == .interstate else { throw ProspectError.source }
                guard profile.offeredIdentifier(board.route) != nil else { throw ProspectError.identifier }
            }
            if service == .carrierConfirmed || service == .brokerConfirmed {
                guard board.route == .interstate || (board.route == .washington && service == .carrierConfirmed),
                      profile.offeredIdentifier(board.route) != nil, profile.role != .labor else { throw ProspectError.source }
            }
            if addressesConcerns && !check.complete(profile) { throw ProspectError.resolution }
        }
        return check
    }
}
