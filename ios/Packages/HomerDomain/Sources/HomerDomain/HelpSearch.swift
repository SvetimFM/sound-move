import Foundation

/// Shared with kit/src/helpmatch.mjs. Inputs are ordinary words, not
/// regular expressions, paths, shortcut names or references to a move.
struct HelpTerms: Sendable {
    let terms: Set<String>
    let nearby: Set<String>
    let phrases: [String]
    let groups: [(Set<String>, Set<String>)]
    let exclusions: [String]
    private let paired: [([String], [String], [String])]

    init(
        terms: String, nearby: String, phrases: String, unless: String = "",
        paired: [(String, String, String)] = [], groups: [(String, String)]
    ) {
        func words(_ text: String) -> Set<String> { Set(text.split(separator: " ").map(String.init)) }
        self.terms = words(terms)
        self.nearby = words(nearby)
        func options(_ text: String) -> [String] {
            text.split(separator: "|").map { " " + $0 + " " }
        }
        self.phrases = options(phrases)
        self.exclusions = options(unless)
        self.paired = paired.map { (options($0.0), options($0.1), options($0.2)) }
        self.groups = groups.map { (words($0.0), words($0.1)) }
    }

    /// A complete supporting word like "move" is not a fragment of "movers".
    /// Swift initializes this once, after the immutable catalogue is available.
    private static let supporting = Set(HelpLibrary.topics.flatMap(\.vocabulary.nearby))

    func score(_ q: HelpQuery) -> Int {
        var strong = terms.intersection(q.words).count * 5
        if q.last.utf8.count >= 4, !Self.supporting.contains(q.last), !terms.contains(q.last),
            terms.contains(where: { $0.hasPrefix(q.last) })
        {
            strong += 3
        }
        for phrase in phrases where q.line.contains(phrase) { strong += 16 }
        // A rental truck or a moving company can share words with housing.
        // Keep explicit phrases while suppressing coincidental pairs.
        if !exclusions.contains(where: { q.line.contains($0) }) {
            for (a, b) in groups where !a.isDisjoint(with: q.words) && !b.isDisjoint(with: q.words) {
                strong += 19
            }
        }
        // Count one strong signal for two independent phrases, in either
        // order. An exception cancels only its own pair.
        func hit(_ words: [String]) -> Bool { words.contains(where: { q.line.contains($0) }) }
        if paired.contains(where: { hit($0.0) && hit($0.1) && !hit($0.2) }) {
            strong += 40
        }
        // A supporting word like "my" or "before" cannot choose a destination.
        return strong > 0 ? strong + min(3, nearby.intersection(q.words).count) : 0
    }
}

struct HelpQuery {
    let line: String
    let words: Set<String>
    let last: String

    init?(_ value: String) {
        var bytes: [UInt8] = [32]
        for scalar in value.decomposedStringWithCompatibilityMapping.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .enclosingMark, .spacingMark: continue
            default: break
            }
            switch scalar.value {
            case 39, 0x2019: continue
            case 65...90: bytes.append(UInt8(scalar.value + 32))
            case 97...122, 48...57: bytes.append(UInt8(scalar.value))
            default: if bytes.last != 32 { bytes.append(32) }
            }
        }
        guard bytes.count > 1 else { return nil }
        if bytes.last != 32 { bytes.append(32) }
        let text = String(decoding: bytes, as: UTF8.self)
        let parts = text.split(separator: " ").map(String.init)
        guard let tail = parts.last else { return nil }
        self.line = text
        self.words = Set(parts)
        self.last = tail
    }

    // Display the existing conditional instructions for an explicit request.
    // Do not treat an address containing the number 911 as such a request.
    var safety: Bool {
        if line == " 911 " || line == " 9 1 1 " || HelpLibrary.danger.contains(where: { line.contains($0) }) {
            return true
        }
        // A blocked exit differs from being unable to leave a review.
        return HelpLibrary.exitRisk.contains { phrase in
            var text = line[...]
            while let range = text.range(of: phrase) {
                let after = text[range.upperBound...]
                if after.isEmpty || HelpLibrary.exitContext.contains(where: { after.hasPrefix($0) }) {
                    return true
                }
                text = text[text.index(after: range.lowerBound)...]
            }
            return false
        }
    }

    /// Equal scores keep catalogue order. Never expose a confidence
    /// number, make a finding about the caller or open a tool on typing.
    func ranked<T>(_ entries: [T], _ terms: (T) -> HelpTerms) -> [T] {
        var kept: [(index: Int, score: Int)] = []
        for (i, entry) in entries.enumerated() {
            let grade = terms(entry).score(self)
            if grade > 0 { kept.append((i, grade)) }
        }
        kept.sort { a, b in a.score == b.score ? a.index < b.index : a.score > b.score }
        return kept.map { entries[$0.index] }
    }
}

struct HelpTopic: Sendable {
    let tool: HelpTool
    let group: HelpWords.Phrase
    let title: HelpWords.Phrase
    let hint: HelpWords.Phrase
    let englishOnly: Bool
    let usesMove: Bool
    let vocabulary: HelpTerms
}

/// No title, room, address, item, household name or quote is part of
/// a search. Identity checks guard returning to a different move.
public struct HelpContext: Equatable, Sendable {
    let household: UUID?
    let move: UUID?
    let closed: Bool

    public init(_ board: MoveBoard? = nil) {
        household = board?.move.householdId
        move = board?.move.id
        closed = board?.stage == .closed
    }
}

public struct HelpChoice: Identifiable, Equatable, Sendable {
    public var id: HelpTool { tool }
    public let tool: HelpTool
    public let title: String
    public let hint: String
    public let scope: String?
    public let language: String?
    public let concern: TruckGuide.Phrase?
    public let housing: HousingTopic?
    fileprivate let epoch: UUID
    fileprivate let englishOnly: Bool

    fileprivate init(
        _ topic: HelpTopic, epoch: UUID, context: HelpContext, words: HelpWords, concern: TruckGuide.Phrase?,
        safety: Bool = false, housing: HousingTopic? = nil
    ) {
        self.epoch = epoch
        tool = topic.tool
        let label = concern.flatMap { HelpWords.Phrase(rawValue: $0.rawValue) } ?? topic.title
        self.housing = housing
        if let page = housing?.page {
            let copy = HousingWords(spanish: words.spanish)
            title = copy(page.title)
            hint = copy(page.summary)
        } else {
            title = safety ? TruckGuide(spanish: words.spanish)[.danger] : words(label)
            hint = words(topic.hint)
        }
        self.concern = concern
        englishOnly = topic.englishOnly
        language = words.spanish && topic.englishOnly ? words(.onlyEnglish) : nil
        if context.move == nil {
            scope = nil
        } else if topic.usesMove {
            scope = words(context.closed ? .closed : .uses)
        } else {
            scope = words(.separate)
        }
    }
}

public struct HelpSection: Identifiable, Equatable, Sendable {
    public var id: String { name.rawValue }
    public let name: HelpWords.Phrase
    public let choices: [HelpChoice]
}

public struct HelpDestination: Sendable, Equatable, Identifiable {
    public let id = UUID()
    public let tool: HelpTool
    public let spanish: Bool
    public let concern: TruckGuide.Phrase?
    public let housing: HousingTopic?
}

public struct HelpSearch: Sendable {
    public enum Mode: Sendable, Equatable { case browse, results, empty, limit }
    public static let limit = 160
    public static let maximumResults = 4
    public let context: HelpContext
    public private(set) var spanish: Bool
    public private(set) var query = ""
    public private(set) var mode: Mode = .browse
    public private(set) var groups: [HelpSection] = []
    public private(set) var directHelp: HelpChoice?
    public private(set) var finished = false
    public var words: HelpWords { HelpWords(spanish: spanish) }
    public var choices: [HelpChoice] { groups.flatMap(\.choices) }
    public var first: HelpChoice? { groups.first?.choices.first }
    public var message: String {
        switch mode {
        case .empty: words(.noMatch)
        case .limit: words(.limit)
        case .browse: words(.topics)
        case .results: choices.count == 1 ? words(.one) : "\(words(.many)) · \(choices.count)"
        }
    }
    public private(set) var epoch = UUID()

    public init(context: HelpContext = .init(), spanish: Bool = false) {
        self.context = context
        self.spanish = spanish
        reload()
    }

    public mutating func type(_ text: String) {
        guard !finished else { return }
        if text.utf16.prefix(Self.limit + 1).count > Self.limit {
            query = ""
            mode = .limit
        } else {
            query = text
            mode = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .browse : .results
        }
        reload()
    }
    public mutating func changeLanguage() {
        guard !finished else { return }
        spanish.toggle()
        reload()
    }

    private mutating func reload() {
        epoch = UUID()
        let question = mode == .results ? HelpQuery(query) : nil
        func choice(_ topic: HelpTopic, _ selected: TruckGuide.Phrase? = nil) -> HelpChoice {
            HelpChoice(topic, epoch: epoch, context: context, words: words, concern: selected)
        }
        let topics = HelpLibrary.topics
        groups.removeAll(keepingCapacity: true)
        if mode == .browse {
            var seen = Set<HelpWords.Phrase>()
            for row in topics where seen.insert(row.group).inserted {
                let list = topics.filter { $0.group == row.group }.map { choice($0) }
                groups.append(.init(name: row.group, choices: list))
            }
        } else if mode != .limit {
            var found = question?.ranked(topics) { $0.vocabulary } ?? []
            // A late pickup may sound like a missing belonging. The delay
            // vocabulary can rule out wording about delivery or waste.
            let concerns = question.map { input in
                input.ranked(HelpLibrary.concerns.filter { entry in
                    entry.0 != .pickup || !entry.1.exclusions.contains(where: { input.line.contains($0) })
                }) { $0.1 }
            } ?? []
            var concern = concerns.first?.0
            if let question {
                let pickup = concerns.contains { $0.0 == .pickup && $0.1.score(question) >= 5 }
                // The office or vehicle may be a second problem. Keep a
                // concrete delivery or payment concern in front of it.
                let direct = HelpLibrary.truckRisks.first { $0.1.score(question) >= 5 }?.0
                let first = found.first?.tool
                let priority =
                    (first == .company || (first == .urgent && (concern == .crew || concern == .pressure)))
                    && (direct == .sent || direct == .held || direct == .pressure)
                    && found.contains { $0.tool == .urgent }
                if pickup || HelpLibrary.paymentReturn.score(question) >= 5 {
                    concern = direct ?? (pickup ? .pickup : .sent)
                } else if priority && !(concern == .sent && direct == .pressure) {
                    concern = direct
                }
                if pickup || priority, let urgent = topics.first(where: { $0.tool == .urgent }) {
                    found.removeAll { $0.tool == .urgent }
                    found.insert(urgent, at: 0)
                }
            }
            // Prefer an explicit return over move-in costs and room checks.
            // Emergency and housing interventions still take precedence.
            let refund = question.flatMap { input in
                found.firstIndex { $0.tool == .refund && $0.vocabulary.score(input) >= 16 }
            }
            if let refund {
                let review = found.remove(at: refund)
                found.insert(review, at: 0)
            }
            let rent = question.flatMap { input in
                HelpLibrary.housing.first { !(refund != nil && $0.0 == .deposit) && $0.1.score(input) >= 5 }?.0
            }
            if rent != nil, let housing = topics.first(where: { $0.tool == .housing }) {
                found.removeAll { $0.tool == .housing }
                found.insert(housing, at: 0)
            }
            let safety = question?.safety == true
            if safety, let urgent = topics.first(where: { $0.tool == .urgent }) {
                found.removeAll { $0.tool == .urgent }
                found.insert(urgent, at: 0)
            }
            let options = found.prefix(Self.maximumResults).map { topic in
                if topic.tool == .housing, let rent {
                    return HelpChoice(topic, epoch: epoch, context: context, words: words, concern: nil, housing: rent)
                }
                if topic.tool == .urgent && safety {
                    return HelpChoice(topic, epoch: epoch, context: context, words: words, concern: nil, safety: true)
                }
                let section = topic.tool == .urgent ? concern : nil
                return choice(topic, section)
            }
            mode = options.isEmpty ? .empty : .results
            if !options.isEmpty { groups = [.init(name: .many, choices: options)] }
        }
        directHelp =
            choices.contains(where: { $0.tool == .urgent })
            ? nil
            : topics.first(where: { $0.tool == .urgent }).map { choice($0) }
    }

    /// Enter only focuses a result in the UI. A separate activation
    /// consumes this exact choice and clears the field before launch.
    public mutating func choose(_ row: HelpChoice, in current: HelpContext) -> HelpDestination? {
        guard !finished else { return nil }
        guard current == context else {
            close()
            return nil
        }
        guard row.epoch == epoch, choices.contains(row) || row == directHelp else { return nil }
        let target = HelpDestination(
            tool: row.tool, spanish: spanish && !row.englishOnly, concern: row.concern, housing: row.housing)
        close()
        return target
    }
    public mutating func close() {
        finished = true
        query = ""
        mode = .browse
        groups.removeAll()
        directHelp = nil
        epoch = UUID()
    }
}
