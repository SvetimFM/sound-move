import Foundation

extension PickupReview {
    public struct Check: Equatable, Sendable {
        public let errors: [Key]
        public let result: Reading?
    }

    public struct Reading: Equatable, Sendable {
        public let kind, advice: Key
        public let amount: Int?
        public let left: Int
        public let wait, need, after: Int?

        private func minutes(_ value: Int, _ words: PickupWords) -> String {
            value == 1 ? words(.minute) : words(.many).replacingOccurrences(of: "{n}", with: String(value))
        }

        public func summary(_ words: PickupWords) -> String {
            guard let amount else { return words(kind) }
            return words(kind).replacingOccurrences(of: "{n}", with: minutes(amount, words))
        }

        public func details(_ words: PickupWords) -> [(label: String, duration: String)] {
            let rows: [(Key, Int?)] = [
                (.leftLabel, left), (.startLabel, wait), (.afterWait, after), (.loadLabel, need),
            ]
            return rows.compactMap { name, value in
                guard let value else { return nil }
                return (words(name), minutes(value, words))
            }
        }
    }

    /// Parse the entire paste as decimal minutes, never a clock or an
    /// expression. Missing and zero have different scheduling meanings.
    private static func number(_ value: String, minimum: Int = 0) -> Int? {
        let digits = value.utf8
        guard (1...4).contains(digits.count), digits.allSatisfy({ (48...57).contains($0) }),
            let parsed = Int(value), (minimum...1440).contains(parsed)
        else { return nil }
        return parsed
    }

    public static func calculate(left: String, wait: String, need: String) -> Check {
        let remain = number(left)
        let delay = number(wait)
        let work = number(need, minimum: 1)
        var errors: [Key] = []
        if remain == nil { errors.append(.badLeft) }
        if delay == nil && !wait.isEmpty { errors.append(.badWait) }
        if work == nil && !need.isEmpty { errors.append(.badNeed) }
        if let remain, remain > 0 && wait.isEmpty && need.isEmpty { errors.append(.missingPair) }
        guard let remain, errors.isEmpty else { return Check(errors: errors, result: nil) }

        let available = delay.map { max(0, remain - $0) }
        func show(_ kind: Key, _ advice: Key, _ amount: Int? = nil) -> Check {
            let reading = Reading(
                kind: kind, advice: advice, amount: amount, left: remain, wait: delay,
                need: work, after: available)
            return Check(errors: [], result: reading)
        }
        guard remain > 0 else { return show(.expired, .avoidRush) }
        if let available {
            guard available > 0 else { return show(.noRoom, .avoidRush) }
            guard let work else { return show(.available, .askNeed, available) }
            if work > available { return show(.shortBy, .avoidRush, work - available) }
            if work == available { return show(.exact, .verifyBoth) }
            return show(.margin, .verifyBoth, available - work)
        }
        guard let work else { return Check(errors: [.missingPair], result: nil) }
        if work > remain { return show(.tooLong, .avoidRush, work - remain) }
        if work == remain { return show(.now, .askStart) }
        return show(.latest, .askStart, remain - work)
    }
}
