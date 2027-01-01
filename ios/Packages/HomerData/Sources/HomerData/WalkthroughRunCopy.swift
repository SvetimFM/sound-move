import Foundation
import HomerDomain

extension WalkthroughRun {
    public var countLine: String {
        let count = session.items.count
        return count == 1 ? "1 suggestion" : "\(count) suggestions"
    }
    public var queuedLine: String {
        if pendingCount == 0 { return "No other views are waiting." }
        return pendingCount == 1 ? "One view is waiting." : "\(pendingCount) views are waiting."
    }
    public var currentStatus: String {
        switch phase {
        case .closed: return "Camera off"
        case .ready, .transferring: return "Opening review…"
        case .paused: return coveragePause ? "Room looks covered" : "Camera paused"
        case .interrupted:
            switch failure {
            case .denied: return "Camera access is off"
            case .unavailable: return "Camera unavailable"
            case .recognition: return "Couldn’t check the last view"
            case .preparation: return "One view was unreadable"
            case .permission: return "Online access changed"
            case nil: return "Walkthrough stopped"
            }
        case .finishing:
            if waitingForInterval { return "Waiting to check the last views…" }
            if session.isStepInFlight { return "Checking the last views…" }
            return "Finishing this room…"
        case .capturing:
            if session.isStepInFlight {
                return pendingCount == 0 ? "Checking a view…" : "Checking a view. \(queuedLine)"
            }
            if preparing { return "Preparing a still image…" }
            if waitingForInterval || pendingCount > 0 { return "Next check in a moment" }
            if preparedViews == 0 { return "Hold steady for the first view" }
            if expectsView { return "Waiting for a clear view" }
            if canRequestAnother { return "Move to a new view or check again" }
            if session.items.isEmpty { return "No suggestions yet. Try another angle." }
            return "Ready for another view"
        }
    }
    public var explanation: String {
        if phase == .interrupted {
            switch failure {
            case .denied: return "Allow camera access in Settings or type a list for this room."
            case .unavailable: return "Try reopening the room or add items by hand."
            case .recognition:
                return
                    "The last request didn’t return a usable result. Retry sends that group of views again. Nothing retries on its own."
            case .preparation:
                return "Homer skipped that image. Continue to check the other views or review just what came back."
            case .permission:
                return "No new views will be sent. Check the move and your online settings before starting again."
            case nil: return "No new views will be sent."
            }
        }
        if phase == .finishing {
            return "The camera is off. Homer is finishing the checks you requested."
        }
        if session.isStepInFlight { return "One request is still in progress. No new views will be sent while paused." }
        if coveragePause {
            return "Homer paused the camera. Check the suggestions or continue if something is missing."
        }
        return "The camera is off. Resume when you’re ready for another view."
    }
    public var finishTitle: String {
        if phase == .paused, pendingCount > 0 { return "Check waiting views and finish" }
        return "Finish room"
    }
    public var retryTitle: String {
        if failure == .preparation {
            return finishingAfterRetry ? "Finish without that image" : "Continue without that image"
        }
        return finishingAfterRetry ? "Retry and finish" : "Retry last check"
    }
    public var reviewReceivedTitle: String {
        return session.items.isEmpty && basis.pendingMeasurements.isEmpty
            ? "Finish without more checks" : "Review what arrived"
    }
    public var waitingAnswerLine: String? {
        guard hasUnsentAnswer else { return nil }
        if pendingCount > 0 || following != nil {
            return "Your answer will go with the next view."
        }
        return "Your answer needs another view. Finishing now leaves it out."
    }
    public var expectedReview: Bool { !session.items.isEmpty || !basis.pendingMeasurements.isEmpty }

    /// A stable reference, not a human label, identifies each chip. Repeated
    /// labels have separate positions. Suggestions remain unconfirmed.
    public struct Chip: Identifiable, Sendable, Equatable {
        public let id: String
        public let title: String
        public let announcement: String
    }
    public var chips: [Chip] {
        let live = session.visibleItems
        return live.enumerated().map { offset, item in
            let estimate = item.basis == .inferred ? "Possible " : ""
            let quantity =
                item.quantityIsEstimate
                ? "About \(item.quantity) × " : (item.quantity == 1 ? "" : "\(item.quantity) × ")
            let title = estimate + quantity + item.label
            return .init(id: item.ref, title: title, announcement: "Suggestion \(offset+1) of \(live.count). \(title)")
        }
    }
}
