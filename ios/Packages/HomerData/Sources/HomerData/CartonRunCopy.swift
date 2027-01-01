import Foundation
import HomerContracts
import HomerDomain

extension CartonRun {
    public var progress: String {
        let count = session.stepIndex
        let seen = session.findings.count
        return "\(count) of \(BoxPackingSession.limit) views checked · \(seen) \(seen==1 ? "suggestion":"suggestions")"
    }

    public var operation: String {
        switch phase {
        case .capturing:
            if sending { return "Checking this view…" }
            if preparing { return "Preparing this view…" }
            if waitingForInterval { return "Waiting for the next check" }
            if expectsView { return "Show the next view" }
            return session.stepIndex == 0 ? "Hold still over the open box" : "Move to a new angle or finish"
        case .paused:
            if !session.reviewReasons.isEmpty { return "Camera stopped · Review by hand" }
            if !session.canRequest { return "All \(BoxPackingSession.limit) views checked" }
            if fullnessPause { return "This box looks full" }
            return "Camera paused"
        case .finishing: return "Checking the remaining views…"
        case .interrupted: return "Camera stopped"
        case .ready: return "Ready for review"
        case .closed: return "Camera closed"
        }
    }

    public var waitingNote: String? {
        var details: [String] = []
        if !sampling && sending { details.append("One check already sent can still finish.") }
        if pendingCount == 1 { details.append("One view is waiting.") }
        if pendingCount > 1 { details.append("\(pendingCount) views are waiting.") }
        if replacedViews > 0 {
            details.append(
                replacedViews == 1
                    ? "A newer view replaced one waiting view." : "Newer views replaced \(replacedViews) waiting views."
            )
        }
        return details.isEmpty ? nil : details.joined(separator: " ")
    }
    public var finishLabel: String {
        if pendingCount == 0 && !sending { return "Review contents" }
        return pendingCount > 1 ? "Finish checks and review" : "Finish check and review"
    }
    public var partialLabel: String {
        if session.stepIndex == 0 { return "Continue by hand" }
        return pendingCount == 0 && !sending ? "Review contents" : "Review just what arrived"
    }
    public var retryLabel: String {
        if interruption == .preparation {
            return finishingAfterRetry ? "Continue remaining checks" : "Take another view"
        }
        return "Retry this view"
    }
}
