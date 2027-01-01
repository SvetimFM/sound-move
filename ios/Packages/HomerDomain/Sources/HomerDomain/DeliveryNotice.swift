import Foundation
import HomerContracts

/// What warrants attention today, separate from the unchanged original
/// observation. An office note or a later state change is not a retraction
/// of a correction. Device timestamps don't decide which account is right.
public struct DeliveryNotice: Equatable, Sendable {
    public enum Focus: String, Sendable { case original, update, correction, arrival, closed, submitted }
    public let focus: Focus
    public let title: String
    public let detail: String
    public let refusal: Bool
    public let releaseReported: Bool
    public var hasCorrection: Bool { focus == .correction }

    public init(kind: ReleaseReportKind, updates: Set<ReleaseContactKind>, state: MoveIssueUpdatedState) {
        let corrected = updates.contains(.correction)
        releaseReported = !updates.isDisjoint(with: [.partial, .released])
        refusal = !corrected && (kind.refusal || updates.contains(.refusal))
        if corrected {
            focus = .correction
            title = "Review the delivery correction"
            detail =
                releaseReported
                ? "Compare the correction with earlier notes. If anything arrived, check each piece separately."
                : "Compare the correction with earlier notes before preparing a request."
        } else if state == .resolved {
            focus = .closed
            title = "Resolved delivery report"
            detail = "Review the outcome you recorded."
        } else if releaseReported {
            focus = .arrival
            title = "Review a reported delivery"
            detail = "Check each piece separately. Close the report only when your concern is resolved."
        } else if state == .submitted {
            focus = .submitted
            title = "Follow up on delivery"
            detail = "Keep the response and any reference number. Check when to follow up."
        } else if !updates.isEmpty {
            focus = .update
            title = "Review delivery updates"
            detail = "Check the latest information and ask for any remaining details in writing."
        } else {
            focus = .original
            title = kind.label
            detail = "Ask for a location, delivery status and any release terms in writing. Keep the response."
        }
    }
}

extension MoveBoard {
    public func deliveryNotice(_ entry: ReleaseEntry) -> DeliveryNotice {
        DeliveryNotice(
            kind: entry.value.report.kind,
            updates: Set(followups(for: entry.id).map { $0.value.contact.kind }),
            state: issues[entry.id]?.value.state ?? .open)
    }

    public func reviewTitle(for incident: MoveIncident) -> String {
        guard case .release(let row) = incident else { return incident.title }
        return deliveryNotice(row).title
    }
}

extension ReleaseReview {
    public var recordedLine: String {
        reportLabel + " · Recorded " + entry.occurredAt.formatted(date: .abbreviated, time: .shortened)
    }

    public func followupLabel(for updateID: UUID) -> String? {
        guard let index = contacts.firstIndex(where: { $0.id == updateID }) else { return nil }
        return "Follow-up \(index + 1)"
    }

    /// Only deleting the last surviving correction changes the default draft policy.
    public func removalWarning(for updateID: UUID) -> String? {
        let corrections = contacts.filter { $0.value.contact.kind == .correction }
        guard corrections.contains(where: { $0.id == updateID }) else { return nil }
        return corrections.count == 1
            ? "Removing the last correction restores the original account and any reported request in new drafts."
            : "Another correction remains. New drafts will still leave out the original account and amounts."
    }
}
