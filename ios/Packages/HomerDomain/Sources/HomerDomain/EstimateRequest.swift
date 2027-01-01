import CryptoKit
import Foundation
import HomerContracts

public extension MoverLeadUpdateIncluded {
    var label: String {
        switch self {
        case .cities: "Cities and states"
        case .windows: "Preferred dates"
        case .access: "Stairs, carry and truck access"
        case .quantities: "Piece and carton counts"
        case .services: "Packing and requested services"
        default: "Other details"
        }
    }
}

/// Build outbound text entirely from an allowlist. Do not interpolate any
/// company profile, offer terms, unstructured item name, room or free text.
public struct EstimateRequest: Sendable, Equatable, Identifiable {
    public typealias Group = MoverLeadUpdateIncluded
    public let moveID: UUID
    public let householdID: UUID
    public let lead: LeadSnapshot?
    public let route: MoveRoute
    public let included: [Group]
    public let text: String
    public let labor: Bool
    private let offerHistory: Set<UUID>
    public var id: String { mark }
    var mark: String {
        let basis = ["request/1", moveID.uuidString, route.forCheck.rawValue,
                     included.map(\.rawValue).joined(separator: ","), text]
        return SHA256.hash(data: Data(basis.joined(separator: "\n").utf8))
            .map { String(format: "%02x", $0) }.joined()
    }

    public init(_ board: MoveBoard, lead: Prospect? = nil, include: Set<Group> = []) {
        moveID = board.move.id
        householdID = board.move.householdId
        self.lead = lead.map { LeadSnapshot(board, $0) }
        offerHistory = lead.map(board.linkedOfferHistory) ?? []
        route = board.route
        labor = lead?.profile?.role == .labor
        var groups: [Group] = []
        var parts = [labor
            ? "Could I get a written estimate for moving help only, without transportation?"
            : "Could we arrange a survey and a written, itemized moving estimate?"]
        for group in Group.allKnown where include.contains(group) {
            let details = Self.details(group, board)
            if !details.isEmpty {
                parts += details
                groups.append(group)
            }
        }
        if labor {
            parts += [
                "Please list crew size, hours, minimums, equipment, materials, travel, waiting and any extra charges. What work is excluded?",
                "Who employs the crew and who gets paid? Please include a total, deposit, payment and cancellation terms and how injuries or damage are handled."
            ]
        } else {
            parts += [
                "Please list inventory and box counts, pickup and delivery windows, estimate type, total, fees, deposit, payment and cancellation terms, and loss and damage options.",
                "Which services are included? What costs extra, at what rates and minimums? If you cannot survey, please explain how you measured this shipment.",
                "Please identify each company’s role, the carrier taking custody, applicable registrations and who gets paid. Thank you."
            ]
        }
        included = groups
        text = parts.joined(separator: "\n\n")
    }

    public func isCurrent(_ board: MoveBoard) -> Bool {
        if let lead, !lead.matches(board) || lead.version == nil { return false }
        let other = EstimateRequest(board, lead: lead.flatMap { board.prospect($0.id) }, include: Set(included))
        return moveID == other.moveID && householdID == other.householdID && mark == other.mark && offerHistory == other.offerHistory
    }

    public static func details(_ group: Group, _ board: MoveBoard) -> [String] {
        switch group {
        case .cities:
            let locations = [("Pickup", board.origin), ("Delivery", board.destination)].compactMap { side, home -> String? in
                guard let a = home?.address, let city = try? ReservationInput.city(a.city),
                      a.country == "US" || a.country == "ZZ" else { return nil }
                let region = a.country == "US" ? MoveRoute.stateCode(a.region) : nil
                return side + " in " + [city, region].compactMap { $0 }.joined(separator: ", ") + "."
            }
            return locations.isEmpty ? [] : [locations.joined(separator: " ")]
        case .windows:
            let disputed = Set(board.competingDates.map(\.kind))
            var dates: [String] = []
            if let day = board.pickup, !disputed.contains(.pickup) {
                dates.append("Preferred pickup · " + day.dates(showYear: true))
            }
            if let day = board.delivery, !disputed.contains(.delivery) {
                dates.append("Preferred delivery · " + day.dates(showYear: true))
            }
            return dates.isEmpty ? [] : [dates.joined(separator: "\n")]
        case .access:
            let rows = board.requirements?.value.locations ?? []
            return rows.isEmpty ? [] : [rows.joined(separator: "\n")]
        case .quantities:
            let inventory = ScopeInventory(board)
            let loose = inventory.loose.reduce(0) { $0 + $1.quantity }
            var counts: [String] = []
            if loose > 0 {
                let note = inventory.numbered > 0 ? "outside the numbered boxes" : "listed separately"
                counts.append("\(loose) \(loose == 1 ? "piece" : "pieces") \(note)")
            }
            if inventory.numbered > 0 { counts.append("\(inventory.numbered) numbered \(inventory.numbered == 1 ? "box" : "boxes")") }
            if inventory.listed > 0 { counts.append("\(inventory.listed) planned \(inventory.listed == 1 ? "box" : "boxes")") }
            guard !counts.isEmpty else { return [] }
            let warning = inventory.ambiguous ? " The two box counts may overlap. Please confirm the count before adding anything." : ""
            return ["Working list, subject to a survey · " + counts.joined(separator: ", ") + "." + warning]
        case .services:
            var services = MovingService.allKnown.filter { board.requirements?.value.services.contains($0) == true }
            if let plan = board.plan, (plan.packing == .mover || plan.packing == .shared), !services.contains(.packing) {
                services.append(.packing)
            }
            if services.isEmpty { return [] }
            return ["Please quote these services separately · " + services.map(\.label).joined(separator: ", ") + "."]
        default: return []
        }
    }

    public var replyPrompts: [String] {
        let main = labor ? ["Crew, date, hours and minimum", "Equipment and services included", "Limits on damage coverage"]
            : ["Company, legal role and registration", "Actual carrier, USDOT or permit", "Survey method and inventory count",
               "Pickup and delivery windows", "Valuation and exclusions"]
        return main + ["Written total and estimate type", "Extras, rates and minimums",
                       "Deposit, payment terms and payee", "Cancellation terms", "Questions and follow-up"]
    }
}

public extension MoverLeadUpdateKind {
    var label: String {
        switch self {
        case .called: "Called"
        case .requested: "Requested an estimate"
        case .survey: "Survey scheduled"
        case .awaiting: "Waiting for a reply"
        case .replied: "Received a reply"
        case .declined: "Passed on this company"
        case .unavailable: "Company unavailable"
        case .reopen: "Reopened"
        default: "Review contact"
        }
    }
    var stopsContact: Bool { self == .declined || self == .unavailable }
}

public struct ContactReview: Sendable, Identifiable {
    public let id = UUID()
    public let snapshot: LeadSnapshot
    public let request: EstimateRequest?
    public var kind: MoverLeadUpdateKind
    public var surveyOn: CalendarDate?
    public var followUpOn: CalendarDate?
    public var confirmed = false

    public init(_ board: MoveBoard, _ lead: Prospect, request: EstimateRequest? = nil) {
        snapshot = LeadSnapshot(board, lead)
        self.request = request
        kind = request == nil ? (lead.paused ? .reopen : .called) : .requested
    }

    func reviewed(_ board: MoveBoard) throws -> MoverLeadUpdate {
        let row = try snapshot.reviewed(board)
        guard let version = row.version, confirmed else { throw ProspectError.confirm }
        if let request {
            guard kind == .requested, request.lead?.id == row.id, request.isCurrent(board) else { throw ProspectError.stale }
        } else if kind == .requested { throw ProspectError.confirm }
        guard (kind == .survey) == (surveyOn != nil), !kind.stopsContact || followUpOn == nil else { throw ProspectError.date }
        if let surveyOn, let followUpOn, CalendarDateMath.daysBetween(surveyOn, followUpOn) < 0 { throw ProspectError.date }
        return .init(type: "mover.lead_update", moveId: snapshot.moveID, leadId: snapshot.id, profileId: version.id,
            previousIds: row.currentUpdates.map(\.id), route: .init(rawValue: board.route.forCheck.rawValue),
            kind: kind, surveyOn: surveyOn, followUpOn: followUpOn, scopeMark: request?.mark, included: request?.included ?? [])
    }
}

public extension Prospect {
    func requestChanged(on board: MoveBoard) -> Bool {
        guard let note = updates.last(where: { $0.value.kind == .requested })?.value else { return false }
        return note.profileId != version?.id || note.route.rawValue != board.route.forCheck.rawValue ||
            note.scopeMark != EstimateRequest(board, lead: self, include: Set(note.included)).mark
    }

    func contactQuestions(on board: MoveBoard, today: CalendarDate) -> [String] {
        guard !paused else { return [] }
        var messages: [String] = []
        if requestChanged(on: board) { messages.append("Your request has changed. Confirm the current details with the company.") }
        if let current = latest?.value {
            if let survey = current.surveyOn, let pickup = board.pickup?.earliestOn,
               CalendarDateMath.daysBetween(survey, pickup) <= 0 {
                messages.append("The survey is on or after the first pickup day. Confirm both dates.")
            }
            if let date = current.followUpOn, CalendarDateMath.daysBetween(today, date) < 0 {
                messages.append("Follow-up overdue · " + date.description)
            }
        }
        return messages
    }

    func nextAction(on board: MoveBoard, now: Date) -> String {
        if let concern = board.outreachConcerns(self, now: now).first { return concern }
        if paused { return "Reopen to resume contact." }
        let review = LeadAssessment(self, route: board.route, now: now)
        let questions = contactQuestions(on: board, today: .civil(now))
        if let urgent = (activeQuestions + questions).first { return urgent }
        if let day = latest?.value.surveyOn { return "Prepare for the survey · " + day.description }
        if let day = latest?.value.followUpOn { return "Follow up · " + day.description }
        if let gap = review.gaps.first { return gap }
        if latest?.value.kind == .replied && offerIDs.isEmpty { return "Review the reply and enter written terms." }
        if !offerIDs.isEmpty { return "Check the offer and who will take custody." }
        if latest?.value.kind == .requested || latest?.value.kind == .awaiting { return "Check for a reply." }
        return "Review a request for a written estimate."
    }
}
