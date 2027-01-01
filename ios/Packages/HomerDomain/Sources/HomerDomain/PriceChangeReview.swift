import Foundation

/// A short, public conversation. It cannot inspect a move, store a reply,
/// issue a payment instruction or compose a message to a particular company.
public struct PriceChangeReview: Sendable {
    public typealias Key = PriceChangeWords.Phrase
    public enum Action: Sendable {
        case choose(Key)
        case back, restart, switchLanguage, leave
    }

    public struct Page: Equatable, Sendable {
        public let title, note: Key
        public let options: [Key]
        public fileprivate(set) var script: [Key] = []
        public fileprivate(set) var notes: [Key] = []
        public fileprivate(set) var sites: [Key] = []

        public func request(spanish: Bool) -> String {
            let words = PriceChangeWords(spanish: spanish)
            return script.map { words($0) }.joined(separator: " ")
        }
    }

    public private(set) var spanish: Bool
    public private(set) var path: [Key] = []
    public private(set) var revision = UUID()
    public private(set) var page: Page?

    public init(spanish: Bool = false) {
        self.spanish = spanish
        page = Self.question(PriceChangeWords.start)
    }

    /// A button belongs to the exact question that produced it. A second
    /// activation, even of a still-valid choice after going back, must fail.
    @discardableResult
    public mutating func apply(_ action: Action, from id: UUID) -> Bool {
        guard revision == id, let current = page else { return false }
        switch action {
        case .choose(let option):
            guard current.options.contains(option), let next = Self.review(path + [option]) else {
                return false
            }
            path.append(option)
            page = next
        case .back:
            guard !path.isEmpty, let previous = Self.review(Array(path.dropLast())) else { return false }
            path.removeLast()
            page = previous
        case .restart:
            guard !path.isEmpty else { return false }
            path = []
            page = Self.question(PriceChangeWords.start)
        case .switchLanguage:
            spanish.toggle()
        case .leave:
            path = []
            page = nil
        }
        revision = UUID()
        return true
    }

    private static func question(_ q: PriceChangeWords.Question) -> Page {
        Page(title: q.title, note: q.note, options: q.options)
    }

    /// Every step must be reachable from the previous one. In particular,
    /// "other" goes directly to the cause with no state or federal assumption.
    static func review(_ path: [Key]) -> Page? {
        var current = question(PriceChangeWords.start)
        guard let trip = path.first else { return current }
        var moment: PriceChangeWords.Moment?
        for key in path {
            guard current.options.contains(key) else { return nil }
            if let next = PriceChangeWords.timing[key] {
                current = question(next)
            } else if let point = PriceChangeWords.moments[key] {
                moment = point
                current = Page(title: .reason, note: point.note, options: PriceChangeWords.topics)
            } else if let moment, let result = PriceChangeWords.results[trip]?[key] {
                current = Page(
                    title: .result, note: moment.note, options: [], script: [moment.ask, result.ask, .only],
                    notes: result.notes, sites: result.sites)
            } else {
                return nil
            }
        }
        return current
    }
}
