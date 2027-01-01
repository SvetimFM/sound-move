import Foundation
import HomerContracts

/// A counted line as written. Keep original units, colors and sizes intact.
/// The same grammar drives proposals from a paste and checks on a citation.
struct CountLine: Sendable, Equatable {
    let label: String
    let count: Int
    var key: String { Self.key(label) }

    private typealias Rule = NSRegularExpression
    private static func rule(_ value: String) -> Rule {
        // Fixed constants generated from kit/src/countlines.mjs.
        try! Rule(pattern: value, options: .caseInsensitive)
    }
    private static let invalid = rule(CountPatterns.invalid)
    private static let stop = rule(CountPatterns.stop)
    private static let compound = rule(CountPatterns.compound)
    private static let name = rule(CountPatterns.name)
    private static let hold = rule(CountPatterns.hold)
    private static let backward = rule(CountPatterns.backward)
    private static let heading = rule(CountPatterns.heading)
    private static let countOnly = rule(CountPatterns.countOnly)
    private static let countLabel = rule(CountPatterns.countLabel)
    static func detachedCount(_ text: String) -> Bool { countOnly.finds(text) }
    static func detachedLabel(_ text: String) -> String? {
        guard text.utf16.count <= 230,
              let match = countLabel.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)),
              let range = Range(match.range(at: 1), in: text)
        else { return nil }
        let label = String(text[range])
        return valid(label) ? label : nil
    }

    private static let formats = [
        (rule(CountPatterns.start), 1, 2), (rule(CountPatterns.end), 2, 1),
        (rule(CountPatterns.marked), 1, 2), (rule(CountPatterns.markedEnd), 2, 1), (rule(CountPatterns.boxes), 1, 2),
    ]

    static func compact(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping.split(whereSeparator: {
            $0 == " " || $0 == "\t" || $0 == "\u{a0}" || $0 == "\u{2007}" || $0 == "\u{202f}"
        }).joined(separator: " ")
    }
    /// The portable list includes a display tag in native labels. Keep
    /// its exact syntax, and never strip a number from a mover's own row.
    static func householdLabel(_ text: String) -> String {
        guard let prefix = text.range(of: #"^Item [0-9]{2,4} · "#, options: .regularExpression) else { return text }
        return String(text[prefix.upperBound...])
    }
    static func key(_ text: String) -> String {
        let source = compact(text).lowercased()
        var parts = source.components(separatedBy: " ")
        if let last = parts.last, let singular = CountPatterns.singular[last] { parts[parts.count - 1] = singular }
        return parts.joined(separator: " ")
    }
    static func carton(_ text: String) -> Bool {
        CountPatterns.cartons.contains(compact(text).lowercased())
    }
    static func qualifiesPrevious(_ text: String) -> Bool {
        hold.finds(text) && backward.finds(text)
    }
    static func section(_ text: String, held: Bool) -> Bool {
        if hold.finds(text) { return true }
        return heading.finds(text) ? false : held
    }
    static func valid(_ label: String) -> Bool {
        !label.isEmpty && label.utf16.count <= 200 && name.finds(label)
            && !invalid.finds(label) && !stop.finds(label) && !compound.finds(label)
            && !label.contains(where: \.isNewline)
    }

    static func read(_ text: String) -> Self? {
        guard text.utf16.count <= 300, !invalid.finds(text), !text.contains(where: \.isNewline) else { return nil }
        let text = compact(text)
        let full = NSRange(location: 0, length: text.utf16.count)
        for (pattern, numberIndex, nameIndex) in formats {
            guard let match = pattern.firstMatch(in: text, range: full) else { continue }
            guard match.range == full, let amount = Range(match.range(at: numberIndex), in: text),
                let labelRange = Range(match.range(at: nameIndex), in: text), let count = Int(text[amount])
            else { return nil }
            let label = String(text[labelRange])
            guard valid(label), count <= (carton(label) ? 100_000 : 10_000),
                ClassERedaction.redactClassE(text) == text
            else { return nil }
            return .init(label: label, count: count)
        }
        return nil
    }
}

extension NSRegularExpression {
    fileprivate func finds(_ text: String) -> Bool {
        firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) != nil
    }
}

enum InventoryCitation {
    private struct Printed: Sendable {
        let page: Int
        let text: String
        let line: CountLine
        var held: Bool
    }

    static func identity(_ text: String) -> String {
        CountLine.carton(text) ? "\0" : CountLine.key(text)
    }

    private static func index(_ pages: [SpanNormalization.PageSlice]) -> [String: Printed] {
        var result = [String: Printed]()
        var seen = Set<String>()
        var held = false
        var previous: String?
        var loose: String?
        var countOnly = false

        func hold(_ label: String) {
            let k = identity(label)
            seen.insert(k)
            result[k] = nil
        }

        for page in pages {
            for raw in page.text.split(whereSeparator: \.isNewline) {
                let text = CountLine.compact(String(raw))
                if text.isEmpty { continue }
                let newHold = CountLine.section(text, held: false)
                if newHold, let previous, CountLine.qualifiesPrevious(text) {
                    result[previous]?.held = true
                }
                held = newHold || (held && CountLine.section(text, held: true))
                previous = nil
                guard let line = CountLine.read(text) else {
                    if CountLine.detachedCount(text) {
                        if let loose { hold(loose) }
                        countOnly = true
                        loose = nil
                    } else {
                        loose = CountLine.detachedLabel(text)
                        if let loose, held || countOnly { hold(loose) }
                        countOnly = false
                    }
                    continue
                }
                loose = nil
                countOnly = false
                let k = identity(line.label)
                // A second row with the same label is a question, even
                // when one of the two counts would fit the household.
                guard seen.insert(k).inserted else {
                    result[k] = nil
                    continue
                }
                result[k] = .init(page: page.page, text: text, line: line, held: held)
                previous = k
            }
        }
        return result
    }

    static func checked(_ items: [QuoteInventoryItem], pages: [SpanNormalization.PageSlice], ocr: [Int: String]? = nil)
        -> [Bool]
    {
        if items.isEmpty { return [] }
        guard items.count <= 500, QuotePageReview.ordered(pages),
            ocr.map({ QuotePageReview.covers(pages, ocr: $0) }) != false
        else {
            return Array(repeating: false, count: items.count)
        }
        let source = index(pages)
        let visible = ocr.map { text in
            index(pages.compactMap { page in text[page.page].map { .init(page: page.page, text: $0) } })
        }
        let labels = items.map { identity($0.description) }
        let counts = labels.reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
        return zip(items, labels).map { item, k in
            guard counts[k] == 1, let span = item.span, let quantity = item.quantity else { return false }
            func supports(_ row: Printed?) -> Bool {
                guard let row, !row.held else { return false }
                return row.page == span.page && row.text == CountLine.compact(span.quote)
                    && row.line.count == quantity
                    && row.line.label.lowercased() == CountLine.compact(item.description).lowercased()
            }
            return supports(source[k]) && (visible.map { supports($0[k]) } ?? true)
        }
    }
}
