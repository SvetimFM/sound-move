import Foundation
import HomerContracts

/// Bounded schedule language shared with the guide. Identifies a proposal
/// or question, never a confirmed appointment. Reject unmatched words.
enum DateLine {
    typealias Kind = MoveBookingRecordedKind
    private typealias V = DateVocabulary

    // A selection can contain hundreds of lines. Compile this closed
    // vocabulary once, independent of anything in the selection.
    private static let service = try! NSRegularExpression(pattern: V.service)
    private static let plain = try! NSRegularExpression(
        pattern: #"^(?:[0-9]{4}-[0-9]{2}-[0-9]{2}|[0-9]{1,2}/[0-9]{1,2}/[0-9]{4})$"#)
    private static let interval = try! NSRegularExpression(pattern: #"^(.+?) (?:to|through|–|-) (.+)$"#)
    private static let enDay = try! NSRegularExpression(pattern: V.enDay)
    private static let esDay = try! NSRegularExpression(pattern: V.esDay)
    private static let enLine = try! NSRegularExpression(pattern: V.enLine)
    private static let esLine = try! NSRegularExpression(pattern: V.esLine)
    private static let change = try! NSRegularExpression(pattern: V.change)
    private static let instead = try! NSRegularExpression(pattern: V.instead)

    private static func captures(_ regex: NSRegularExpression, _ text: String) -> [String]? {
        guard
            let result = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
        else { return nil }
        return (1..<result.numberOfRanges).map { index in
            guard let range = Range(result.range(at: index), in: text) else { return "" }
            return String(text[range])
        }
    }
    private static func kind(_ token: String) -> Kind {
        token.hasPrefix("p") || token.hasPrefix("rec") ? .pickup : .delivery
    }
    static func services(_ line: String) -> Set<Kind> {
        let lower = line.lowercased()
        return Set(
            service.matches(in: lower, range: NSRange(lower.startIndex..., in: lower)).compactMap { result in
                guard let range = Range(result.range(at: 1), in: lower) else { return nil }
                return kind(String(lower[range]))
            })
    }
    private static func position(_ names: [String], _ input: String, short: Bool = true) -> Int? {
        names.firstIndex(where: { $0 == input || (short && String($0.prefix(3)) == input) })
    }
    private static func weekday(_ token: String, short: Bool) -> String? {
        let spelling = ["miercoles": "miércoles", "sabado": "sábado", "mie": "mié", "sab": "sáb"][token] ?? token
        guard let index = position(V.days, spelling, short: short) ?? position(V.dias, spelling, short: short) else {
            return nil
        }
        return V.days[index]
    }
    /// Use a narrow English representation in the internal date parser.
    /// Only complete date tokens accepted by that parser can become hints.
    private static func atom(_ text: String) -> String? {
        if let day = weekday(text, short: false) { return day }
        if captures(plain, text) != nil { return text }
        let en = captures(enDay, text)
        let parts = en ?? captures(esDay, text)
        guard let parts, let month = en != nil ? position(V.months, parts[1]) : position(V.meses, parts[2]) else {
            return nil
        }
        var words: [String] = []
        if !parts[0].isEmpty {
            guard let name = weekday(parts[0], short: true) else { return nil }
            words.append(name)
        }
        words += [V.months[month], parts[en == nil ? 1 : 2]]
        if !parts[3].isEmpty { words.append(parts[3]) }
        return words.joined(separator: " ")
    }

    static func value(_ raw: String, kind expected: Kind) -> String? {
        guard raw.utf16.count <= 280 else { return nil }
        let line = raw.precomposedStringWithCanonicalMapping.lowercased().split(separator: " ").joined(separator: " ")
        let en = captures(enLine, line)
        guard let tokens = en ?? captures(esLine, line), kind(tokens[1]) == expected, var value = tokens.last else {
            return nil
        }
        if value.hasSuffix(".") || value.hasSuffix("?") { value.removeLast() }
        if let move = captures(change, value) {
            // Without a change verb "from A to B" could describe a window.
            guard !tokens[0].isEmpty || (en == nil && !tokens[2].isEmpty),
                let from = atom(move[0]), let to = atom(move[1])
            else { return nil }
            return "from \(from) to \(to)"
        }
        if let pair = captures(instead, value) {
            guard let new = atom(pair[0]), let old = atom(pair[1]) else { return nil }
            if WeekdayChange.supported("from \(old) to \(new)") { return "from \(old) to \(new)" }
            return "\(new) instead of \(old)"
        }
        if let day = atom(value) { return day }
        if let span = captures(interval, value),
            let first = atom(span[0]), let last = atom(span[1])
        {
            return "\(first) to \(last)"
        }
        return nil
    }
}
