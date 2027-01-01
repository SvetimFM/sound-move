import Foundation

/// A reminder to make an independent decision. This is neither an
/// identification of the material nor a clearance to pack other items.
/// There is no record field, network access or shared history.
extension PackingReason {
    public static func check(_ label: String, notes: String? = nil) -> [PackingReason] {
        var result = Set<PackingReason>()
        scan(label, into: &result)
        if let notes { scan(notes, into: &result) }
        return result.isEmpty ? [] : Self.allCases.filter(result.contains)
    }

    public static func ordered(_ reasons: some Sequence<PackingReason>) -> [PackingReason] {
        let selected = Set(reasons)
        return Self.allCases.filter(selected.contains)
    }
}

extension PackingReason {
    private struct Cue: Sendable {
        let type: PackingReason?
        let tail: [String]
        func matches(_ words: [String], at index: Int) -> Bool {
            guard index + tail.count < words.count else { return false }
            for (n, word) in tail.enumerated() where words[index + n + 1] != word { return false }
            return true
        }
    }

    // A fixed first-word lookup. All phrases are short and normalized
    // by the generator. Longer accessory clues win at a shared start.
    private static let cues: [String: [Cue]] = {
        var result = [String: [Cue]]()
        for (type, lines) in PackingReason.lists {
            for line in lines.split(separator: "|") {
                let parts = line.split(separator: " ")
                guard let head = parts.first else { continue }
                let rule = Cue(type: type, tail: parts.dropFirst().map(String.init))
                result[String(head), default: []].append(rule)
            }
        }
        return result
    }()

    private static func words(_ text: String) -> [String] {
        var pieces = [String]()
        var word = [UInt8]()
        func complete() {
            guard !word.isEmpty else { return }
            pieces.append(String(decoding: word, as: UTF8.self))
            word.removeAll(keepingCapacity: true)
        }
        for c in text.decomposedStringWithCompatibilityMapping.lowercased().unicodeScalars {
            switch c.properties.generalCategory {
            case .nonspacingMark, .spacingMark, .enclosingMark, .format: continue
            default: break
            }
            switch c.value {
            case 48...57, 97...122: word.append(UInt8(c.value))
            default: complete()
            }
        }
        complete()
        return pieces
    }

    private static func scan(_ text: String, into reasons: inout Set<PackingReason>) {
        guard !text.isEmpty else { return }
        let parts = words(text)
        var i = 0
        while i < parts.count {
            guard let candidates = cues[parts[i]] else {
                i += 1
                continue
            }
            var skip = 0
            for rule in candidates where rule.type == nil && rule.matches(parts, at: i) {
                skip = max(skip, rule.tail.count)
            }
            if skip > 0 {
                i += skip + 1
                continue
            }
            for rule in candidates {
                if let value = rule.type, !reasons.contains(value), rule.matches(parts, at: i) {
                    reasons.insert(value)
                }
            }
            i += 1
        }
    }
}

extension ItemProjection {
    public var packingReasons: [PackingReason] {
        let matched = PackingReason.check(label, notes: disassemblyNotes)
        return highValue ? PackingReason.ordered(matched + [.valuable]) : matched
    }
}

extension BoxProjection {
    public func packingReasons(items: [ItemProjection]) -> [PackingReason] {
        let linked = Set(itemIds)
        let contents = items.filter { linked.contains($0.id) }.flatMap(\.packingReasons)
        return PackingReason.ordered(PackingReason.check(contentsSummary ?? "") + contents)
    }
}

/// Keep the drawn boundary visible without changing the original inventory.
/// A previously linked record still matters even if the item disposition
/// changed while the carton was in transit.
public struct PackingAttention: Sendable {
    public struct Line: Identifiable, Sendable {
        public enum Subject: Hashable, Sendable {
            case item(UUID)
            case box(UUID)
        }
        public let id: Subject
        public let reasons: [PackingReason]
        public let title: String
    }
    public let lines: [Line]
    public init(items: [ItemProjection]) {
        let result = items.compactMap { item -> Line? in
            let match = item.packingReasons
            guard !match.isEmpty else { return nil }
            return Line(id: .item(item.id), reasons: match, title: item.label)
        }
        lines = Self.prioritize(result)
    }

    private static func prioritize(_ result: [Line]) -> [Line] {
        result.filter { $0.reasons.contains(.urgent) } + result.filter { !$0.reasons.contains(.urgent) }
    }

    public init(_ board: MoveBoard) {
        let linked = Set(board.boxes.flatMap(\.itemIds))
        let relevant = Set(board.moving.map(\.id)).union(linked)
        var found = [UUID: [PackingReason]]()
        var result = [Line]()
        for item in board.items where relevant.contains(item.id) {
            let match = item.packingReasons
            guard !match.isEmpty else { continue }
            found[item.id] = match
            if !linked.contains(item.id) {
                result.append(Line(id: .item(item.id), reasons: match, title: item.label))
            }
        }
        for box in board.boxes {
            let content = box.itemIds.compactMap { found[$0] }.flatMap { $0 }
            let reasons = PackingReason.ordered(PackingReason.check(box.contentsSummary ?? "") + content)
            if !reasons.isEmpty {
                result.append(Line(id: .box(box.id), reasons: reasons, title: "#\(box.number)"))
            }
        }
        self.lines = Self.prioritize(result)
    }
}
