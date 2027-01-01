import Foundation

/// One temporary visit. Deliberate selections, detected words and the
/// recovery steps a person has opened have separate lifetimes. The text
/// of the message is never a property of this state.
public struct PaymentHelpSession: Sendable {
    public private(set) var screen = UUID()
    public private(set) var review: PaymentReview
    public private(set) var recovery: Bool
    public private(set) var spanish: Bool
    public private(set) var expanded: Set<PaymentRecovery> = []
    public private(set) var more: Set<PaymentWords.Phrase> = []
    public let allowsExcerpt: Bool
    public private(set) var closed = false

    public init(
        spanish: Bool = false, recovery: Bool = false,
        message: IncomingMessage? = nil, allowsExcerpt: Bool = true
    ) {
        self.spanish = spanish
        self.recovery = recovery
        self.allowsExcerpt = allowsExcerpt
        if let message, allowsExcerpt, !recovery { review = PaymentReview(message) } else { review = PaymentReview() }
    }

    public var words: PaymentWords { .init(spanish: spanish) }
    public var feedback: String? {
        if review.tooLong { return words(.tooLong) }
        guard let found = review.matches else { return nil }
        return words(found.isEmpty ? .none : .limits)
    }

    public mutating func switchLanguage(on key: UUID) {
        guard key == screen, !closed else { return }
        spanish.toggle()
        screen = UUID()
    }

    public mutating func changeTask(on key: UUID) {
        guard key == screen, !closed else { return }
        recovery.toggle()
        clear()
    }

    public mutating func check(_ text: String, on key: UUID) {
        guard key == screen, !closed, !recovery, allowsExcerpt else { return }
        review.review(text)
        screen = UUID()
    }

    public mutating func choose(_ topic: PaymentTopic, _ on: Bool, on key: UUID) {
        guard key == screen, !closed, !recovery else { return }
        if on { review.chosen.insert(topic) } else { review.chosen.remove(topic) }
    }

    public mutating func reveal(_ method: PaymentRecovery, _ on: Bool, on key: UUID) {
        guard key == screen, !closed, recovery else { return }
        if on { expanded.insert(method) } else { expanded.remove(method) }
    }

    public mutating func revealMore(_ step: PaymentWords.Phrase, _ on: Bool, on key: UUID) {
        guard key == screen, !closed, recovery, PaymentWords.extra.contains(step) else { return }
        if on { more.insert(step) } else { more.remove(step) }
    }

    public mutating func clear() {
        screen = UUID()
        review = PaymentReview()
        expanded.removeAll()
        more.removeAll()
    }

    public mutating func close() {
        clear()
        closed = true
    }
}
