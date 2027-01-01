import Foundation
import HomerContracts

public typealias ReleaseEntry = MoveRecord<MoveReleaseRecorded>
public typealias ReleaseFollowup = MoveRecord<MoveReleaseContactRecorded>

extension ReleaseReportKind {
    public var label: String {
        switch self {
        case .late: "The delivery window passed"
        case .noReply: "I haven’t heard back"
        case .deliveryRefused: "They declined to deliver"
        case .locationRefused: "They declined to give the location"
        case .bothRefused: "They declined delivery and the location"
        default: "Delivery problem"
        }
    }

    public var refusal: Bool {
        [.deliveryRefused, .locationRefused, .bothRefused].contains(self)
    }
}

extension ReleaseReportBasis {
    public var label: String {
        switch self {
        case .invoice: "Full bill"
        case .extra: "Extra charge"
        case .dueNow: "Amount requested now"
        default: "Basis unclear"
        }
    }
}

extension ReleaseContactKind {
    public var label: String {
        switch self {
        case .office: "Company contact"
        case .agency: "Agency contact"
        case .refusal: "Refusal reported"
        case .location: "Location provided"
        case .promise: "Delivery promised"
        case .partial: "Partial delivery reported"
        case .released: "Release reported"
        case .correction: "Correction"
        default: "Other update"
        }
    }
}

public enum ReleaseProblem: LocalizedError, Equatable {
    case choose, basis, contact, stale, correction
    public var errorDescription: String? {
        switch self {
        case .choose: "Choose what happened. A delay or no reply can be recorded separately from an explicit refusal."
        case .basis: "Enter the requested amount or leave its basis unclear."
        case .contact: "Add a short description of what happened."
        case .stale: "This report changed. Review the current entry before adding an update."
        case .correction: "Check the correction before including any earlier figures."
        }
    }
}

private func checkReleaseText(_ value: String?) throws {
    guard let value else { return }
    guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw MoveInputError.required }
    let clean = value.precomposedStringWithCompatibilityMapping
    guard ClassERedaction.redactClassE(clean) == clean,
        !value.unicodeScalars.contains(where: {
            CharacterSet.controlCharacters.contains($0) && $0.value != 10
                || (0x202a...0x202e).contains($0.value) || (0x2066...0x2069).contains($0.value)
        })
    else { throw MoveInputError.access }
}

extension ReleaseReport {
    public func checkRelease() throws {
        guard ReleaseReportKind.allKnown.contains(kind) else { throw ReleaseProblem.choose }
        guard demanded != nil || basis == .unknown else { throw ReleaseProblem.basis }
        guard [demanded, offered, paid].compactMap({ $0 }).allSatisfy(MoveMoney.isValid)
        else { throw MoveInputError.price }
        try checkReleaseText(note)
        try checkReleaseText(company)
        guard MoveTextPrivacy.publicField(company), company?.contains(where: \.isNewline) != true
        else { throw MoveInputError.businessOnly }
        do { try validate() } catch { throw MoveInputError.invalid }
    }

    public var demandLine: String? {
        demanded.map { "Reported request · " + basis.label + " · " + MoveMoney.display($0) }
    }

    /// Recollections, neither cumulative nor necessarily separate payments.
    public var moneyNotes: [String] {
        var result = [String]()
        if let offered { result.append("I recorded offering · " + MoveMoney.display(offered)) }
        if let paid { result.append("I recorded paying · " + MoveMoney.display(paid)) }
        return result
    }

    public var history: String {
        ([company, demandLine].compactMap { $0 } + moneyNotes + [note].compactMap { $0 }).joined(separator: "\n")
    }
}

extension ReleaseContact {
    public func checkRelease() throws {
        guard !detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ReleaseProblem.contact }
        try checkReleaseText(detail)
        do { try validate() } catch { throw MoveInputError.invalid }
    }
}

/// Only the resident chooses an offer version. A blank number stays missing.
public struct ReleaseInput: Sendable {
    public var kind: ReleaseReportKind?
    public var company = ""
    public var demand = ""
    public var basis: ReleaseReportBasis = .unknown
    public var offered = ""
    public var paid = ""
    public var note = ""
    public var offerID: UUID?
    public init() {}

    public func report() throws -> ReleaseReport {
        guard let kind else { throw ReleaseProblem.choose }
        func optional(_ value: String) -> String? {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        let report = try ReleaseReport(
            kind: kind, company: optional(company), basis: basis,
            demanded: MoveMoney.parse(demand), offered: MoveMoney.parse(offered), paid: MoveMoney.parse(paid),
            note: optional(note))
        try report.checkRelease()
        return report
    }
}

/// A snapshot of just this incident. Used to reject stale follow-ups,
/// status changes and previously prepared copies. Never serialized.
public struct ReleaseRevision: Hashable, Sendable {
    let move: UUID
    public let reportID: UUID
    let updates: [UUID]
    let status: [UUID]
    let offer: UUID?

    public init(_ entry: ReleaseEntry, in board: MoveBoard) {
        move = board.move.id
        reportID = entry.id
        updates = board.followups(for: entry.id).map(\.id)
        status = board.releaseOutcomes(for: entry.id).map(\.id)
        offer = board.releaseOffer(entry)?.id
    }
}

extension MoveBoard {
    /// Local position before status sorting. Never used as a case number or a record ID.
    public func deliveryReportLabel(_ id: UUID) -> String? {
        guard let index = releases.firstIndex(where: { $0.id == id }) else { return nil }
        return "Report \(index + 1)"
    }

    public func releaseOffer(_ entry: ReleaseEntry) -> Offer? {
        offers.first { $0.id == entry.value.offerId && [.estimate, .agreed].contains($0.value.kind) }
    }

    public func followups(for report: UUID) -> [ReleaseFollowup] {
        releaseContacts.filter { $0.value.reportId == report }
    }

    /// A resident arriving from a prompt should see that same issue first.
    public var reportsForReview: [MoveIncident] {
        let pending = pendingRelease?.id
        let ordered = incidents
        let active = ordered.filter { issues[$0.id]?.value.state != .resolved }
        return active.filter { $0.id == pending } + active.filter { $0.id != pending }
            + ordered.filter { issues[$0.id]?.value.state == .resolved }
    }

    public func releaseOutcomes(for report: UUID) -> [MoveRecord<MoveIssueUpdated>] {
        entries.compactMap { event in
            guard case .moveIssueUpdated(let value) = event.event, value.entryId == report else { return nil }
            return .init(event, value)
        }
    }

    public var pendingRelease: ReleaseEntry? {
        releases.last { issues[$0.id]?.value.state != .resolved }
    }

    public func releasePrompt(_ entry: ReleaseEntry) -> MovePrompt {
        let notice = deliveryNotice(entry)
        return MovePrompt(
            notice.title, notice.detail, .issues, id: "release-" + entry.id.uuidString,
            incident: IncidentTarget(entry.id, on: self))
    }
}

/// The five federal document questions are reminders, never a filing
/// decision. A local number, PDF or ledger entry cannot tick any of them.
public struct ReleaseReview: Sendable {
    public let entry: ReleaseEntry
    public let reportLabel: String
    public let contacts: [ReleaseFollowup]
    public let offer: Offer?
    public let revision: ReleaseRevision
    public let outcomes: [MoveRecord<MoveIssueUpdated>]
    public let guidance: String
    public let evidence: [String]
    public let source: URL?
    public let notice: DeliveryNotice
    public var hasCorrection: Bool { notice.hasCorrection }
    public var releaseReported: Bool { notice.releaseReported }

    public init(_ entry: ReleaseEntry, in board: MoveBoard) {
        self.entry = entry
        reportLabel = board.deliveryReportLabel(entry.id) ?? "Delivery report"
        contacts = board.followups(for: entry.id)
        offer = board.releaseOffer(entry)
        revision = .init(entry, in: board)
        outcomes = board.releaseOutcomes(for: entry.id)
        notice = DeliveryNotice(
            kind: entry.value.report.kind, updates: Set(contacts.map { $0.value.contact.kind }),
            state: board.issues[entry.id]?.value.state ?? .open)
        let guide = TruckGuide()
        if board.usesMover, board.route == .interstate, notice.refusal {
            guidance =
                "For an interstate household shipment, ask FMCSA which complaint applies. If you lack a document, ask about another category."
            source = CarrierHelp.federalRefusal
            evidence = [
                "Written estimate", "Bill of lading", "Receipt for payment made or offered",
                "Record of refusal to deliver or disclose the location after payment",
                "Amount the mover asked for to deliver",
            ]
        } else {
            if board.usesMover, board.route == .washington {
                guidance =
                    "If the entire household move is within Washington, contact UTC. If safe, try a supervisor first."
                source = guide.site(.waHelp)
            } else if board.usesMover, board.route == .interstate {
                guidance =
                    "Check the delivery window and request the status in writing. Ask FMCSA about an interstate household shipment."
                source = guide.site(.federalFAQ)
            } else {
                guidance = guide[.route]
                source = nil
            }
            evidence = [
                "Agreement and delivery window", "Inventory and shipping papers",
                "Requests for money and proof of payment made or offered",
                "Messages, attempts to reach the office and replies",
            ]
        }
    }

    public var questions: String {
        if hasCorrection || releaseReported {
            return
                "Please confirm the current delivery status, the location of anything still in transit and the next steps in writing."
        }
        return
            "Please confirm which carrier holds my shipment, where it is and when delivery is expected. If there is a hold, please send the reason, amount and release terms in writing, with a supervisor’s number."
    }
}
