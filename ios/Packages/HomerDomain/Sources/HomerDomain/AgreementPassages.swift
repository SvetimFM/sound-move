import Foundation
import HomerContracts

/// A cue for the reader, independent from a recognized field. Excerpts live
/// only in the temporary review. A location is still useful for a redacted line.
public struct AgreementPassage: Identifiable, Sendable, Hashable {
    public let page: Int?
    public let line: Int
    public let excerpt: String?
    public var id: String { location }
    public var location: String {
        if let page { return "Page \(page) · line \(line)" }
        return "Line \(line)"
    }
}
public struct AgreementSection: Identifiable, Sendable, Hashable {
    public let id: AgreementTopic
    public fileprivate(set) var count = 0
    public fileprivate(set) var passages: [AgreementPassage] = []
}

struct AgreementPassages {
    private var sections: [AgreementTopic: AgreementSection] = [:]
    private(set) var skipped = 0
    var list: [AgreementSection] { AgreementTopic.allCases.compactMap { sections[$0] } }

    private static let punctuation = try! NSRegularExpression(pattern: "[^a-z0-9]+")
    mutating func inspect(_ text: Substring, page: Int?, line: Int) {
        guard text.utf8.count >= 4 else { return }
        guard text.utf8.count <= 4_096 else {
            skipped += 1
            return
        }
        let original = text.trimmingCharacters(in: .whitespaces)
        let lower = original.lowercased()
        let words = Self.punctuation.stringByReplacingMatches(
            in: lower, range: NSRange(lower.startIndex..., in: lower), withTemplate: " ")
        let range = NSRange(words.startIndex..., in: words)
        guard range.length >= 4 else { return }
        var excerpt: AgreementPassage?
        for (topic, pattern) in AgreementTopic.patterns where pattern.firstMatch(in: words, range: range) != nil {
            var section = sections[topic] ?? .init(id: topic)
            section.count += 1
            if section.passages.count < 3 {
                if excerpt == nil {
                    let show =
                        original.unicodeScalars.count <= 280 && MoveTextPrivacy.publicField(original)
                        && ClassERedaction.canShareDraft(original)
                    excerpt = .init(page: page, line: line, excerpt: show ? original : nil)
                }
                if let excerpt { section.passages.append(excerpt) }
            }
            sections[topic] = section
        }
    }
}

extension OfferReading {
    /// Accept only explicit US text dates. A compact range carries its final
    /// year across days or months in the same year. Never guess another year.
    static func agreementWindow(_ raw: String, single: Bool) -> DateWindow? {
        guard raw.utf8.count <= 150 else { return nil }
        let text = raw.lowercased().replacingOccurrences(of: " through ", with: " to ")
            .replacingOccurrences(of: " — ", with: " to ")
        if let basic = labeledWindow(text, single: single),
            basic.earliestOn.year <= 2199 && basic.latestOn.year <= 2199
        {
            return basic
        }
        if let parts = components(AgreementMonth.named, text),
            let date = namedDay(parts[0], parts[1], parts[2])
        {
            return .init(earliestOn: date, latestOn: date, flexibility: .exact)
        }
        guard !single else { return nil }
        if let parts = components(AgreementMonth.compact, text),
            let a = namedDay(parts[0], parts[1], parts[4]),
            let b = namedDay(parts[2].isEmpty ? parts[0] : parts[2], parts[3], parts[4]),
            a.description <= b.description
        {
            return .init(earliestOn: a, latestOn: b, flexibility: a == b ? .exact : .flexible)
        }
        let pair = text.replacingOccurrences(of: " – ", with: " to ").replacingOccurrences(of: " - ", with: " to ")
            .components(separatedBy: " to ")
        guard pair.count == 2, let left = components(AgreementMonth.named, pair[0]),
            let right = components(AgreementMonth.named, pair[1]),
            let a = namedDay(left[0], left[1], left[2]), let b = namedDay(right[0], right[1], right[2]),
            a.description <= b.description
        else { return nil }
        return .init(earliestOn: a, latestOn: b, flexibility: a == b ? .exact : .flexible)
    }

    private static func components(_ regex: NSRegularExpression, _ text: String) -> [String]? {
        guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).map { i in
            guard let range = Range(match.range(at: i), in: text) else { return "" }
            return String(text[range])
        }
    }

    private static func namedDay(_ month: String, _ day: String, _ year: String) -> CalendarDate? {
        guard let idx = AgreementMonth.names.firstIndex(where: { $0 == month || $0.prefix(3) == month }),
            let d = Int(day), let y = Int(year), (1900...2199).contains(y)
        else { return nil }
        let value = CalendarDate(year: y, month: idx + 1, day: d)
        return try? JSONDecoder().decode(CalendarDate.self, from: Data("\"\(value.description)\"".utf8))
    }
}
