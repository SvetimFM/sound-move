import Foundation
import HomerContracts

/// Disposition of the two stops in one reading. The only durable evidence
/// of a held date is "held". The alternate date and OCR text stay out of
/// the household log. A missing audit never establishes support.
public struct QuoteScheduleAudit: Hashable, Sendable, Codable {
    public enum Outcome: String, Hashable, Sendable, Codable {
        case absent, held, supported
    }
    public let pickup: Outcome
    public let delivery: Outcome
    var description: String { "Windows \(pickup.rawValue) \(delivery.rawValue)" }

    init?(proposal: QuoteExtraction, checks: [String: FactSpanCheck]) {
        guard proposal.pickupWindow != nil || proposal.deliveryWindow != nil else { return nil }
        func outcome(_ reading: SourcedDateWindow?, _ key: String) -> Outcome {
            if reading == nil { return .absent }
            return checks[key]?.verified == true ? .supported : .held
        }
        pickup = outcome(proposal.pickupWindow, ScheduleCitation.pickup)
        delivery = outcome(proposal.deliveryWindow, ScheduleCitation.delivery)
    }

    init?(_ section: String) {
        let parts = section.components(separatedBy: " ")
        guard parts.count == 3, let origin = Outcome(rawValue: parts[1]), let arrival = Outcome(rawValue: parts[2]),
            origin != .absent || arrival != .absent
        else { return nil }
        pickup = origin
        delivery = arrival
        guard description == section else { return nil }
    }

    /// Recheck the retained original citation before relying on it. This
    /// recheck can only withdraw support. It cannot replace the local pass
    /// that read every page, including changes outside these two lines.
    func matches(_ quote: QuoteExtraction, review: QuotePageReview?) -> Bool {
        guard let review, pickup != .absent || delivery != .absent else { return false }
        func agrees(_ field: ScheduleConcern.Field, _ outcome: Outcome, _ claim: SourcedDateWindow?) -> Bool {
            guard outcome == .supported else { return claim == nil }
            guard review.complete, (1...QuotePageReview.pageLimit).contains(review.count),
                let claim, let span = claim.span, (1...review.count).contains(span.page),
                span.quote.utf8.count <= 4096
            else { return false }
            let evidence = VisibleSchedule(pages: [(span.page, span.quote)])
            return evidence.check(field, window: claim.value, page: span.page) == nil
                && evidence.includes(claim, field: field, pageText: span.quote)
        }
        guard agrees(.pickup, pickup, quote.pickupWindow), agrees(.delivery, delivery, quote.deliveryWindow) else {
            return false
        }
        if let first = quote.pickupWindow?.value, let last = quote.deliveryWindow?.value {
            return first.latestOn.description <= last.earliestOn.description
        }
        return true
    }
}
