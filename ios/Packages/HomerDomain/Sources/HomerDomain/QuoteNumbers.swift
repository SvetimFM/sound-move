import Foundation
import HomerContracts

extension NSRegularExpression {
    func numericMatch(_ text: String) -> NSTextCheckingResult? {
        firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count))
    }
    func numericTest(_ text: String) -> Bool { numericMatch(text) != nil }
}

extension NSTextCheckingResult {
    func numericGroup(_ index: Int, in value: String) -> String? {
        guard let position = Range(range(at: index), in: value) else { return nil }
        return String(value[position])
    }
}

/// Exact entries and cited tokens use the same signs, grouping, limits and units.
/// A manual USD field can take a bare integer. A document still needs currency
/// or explicit money formatting and its context is checked separately.
public enum QuoteNumbers {
    private typealias P = QuoteNumberPatterns
    static func compact(_ raw: String) -> String {
        let text = raw.precomposedStringWithCanonicalMapping
        return P.spaces.stringByReplacingMatches(
            in: text, range: NSRange(location: 0, length: text.utf16.count), withTemplate: " "
        ).trimmingCharacters(in: CharacterSet(charactersIn: " "))
    }

    /// Compare service names for a possible repeated charge. Never
    /// normalize the actual wording presented or stored for review.
    static func serviceName(_ raw: String) -> String {
        let lower = compact(raw).lowercased()
        return P.serviceBreaks.stringByReplacingMatches(
            in: lower, range: NSRange(location: 0, length: lower.utf16.count), withTemplate: "")
    }

    public static func supported(_ value: Money, signed: Bool = false) -> Bool {
        value.currency == "USD" && value.amountCents <= MoveMoney.upperBound
            && value.amountCents >= (signed ? -MoveMoney.upperBound : 0)
    }

    public static func validShipment(_ value: Double) -> Bool {
        value.isFinite && value > 0 && value < 10_000_000 && (value * 1000).rounded() / 1000 == value
    }

    private static func cents(_ match: NSTextCheckingResult, in text: String, plain: Bool) -> Int? {
        func group(_ index: Int) -> String? { match.numericGroup(index, in: text) }
        let opening = group(1) != nil
        let outer = group(2)
        let marker = group(3)
        let inner = group(4)
        let trailing = group(6) != nil
        let closing = group(7) != nil
        guard let magnitude = group(5), opening == closing, outer == nil || inner == nil,
            !opening || (outer == nil && inner == nil),
            !trailing || marker == nil || marker == "$",
            plain || marker != nil || trailing || magnitude.contains(",") || magnitude.contains(".")
        else { return nil }
        let parts = magnitude.replacingOccurrences(of: ",", with: "").split(separator: ".")
        guard let digits = parts.first, let dollars = Int(digits) else { return nil }
        var cents = dollars * 100
        if parts.count == 2 {
            guard let minor = Int(parts[1]) else { return nil }
            cents += parts[1].count == 1 ? minor * 10 : minor
        }
        let negative = opening || (outer ?? inner ?? "+") != "+"
        guard cents <= MoveMoney.upperBound, !negative || cents > 0 else { return nil }
        return negative ? -cents : cents
    }

    public static func inputMoney(_ value: String, signed: Bool = false) -> Money? {
        guard value.utf16.count <= 64 else { return nil }
        let text = compact(value).lowercased()
        guard !P.unsafe.numericTest(text), let match = P.exact.numericMatch(text),
            let amount = cents(match, in: text, plain: true),
            signed || amount >= 0
        else { return nil }
        return Money(amountCents: amount, currency: "USD")
    }

    public static func inputMeasurement(_ value: String, pounds: Bool) -> Double? {
        guard value.utf16.count <= 64 else { return nil }
        let text = compact(value).lowercased()
        guard !P.unsafe.numericTest(text), let match = P.measured.numericMatch(text),
            let magnitude = match.numericGroup(1, in: text),
            let parsed = Double(magnitude.replacingOccurrences(of: ",", with: "")), validShipment(parsed)
        else { return nil }
        if let unit = match.numericGroup(2, in: text), !(pounds ? P.pounds : P.feet).numericTest(unit) { return nil }
        return parsed
    }

    struct Token<Value> {
        let value: Value
        let template: String
        let text: String
    }

    private static func scan<T>(
        _ text: String, pattern: NSRegularExpression, before: NSRegularExpression, after: NSRegularExpression,
        value: (NSTextCheckingResult, String, String) -> T?
    ) -> [Token<T>] {
        guard text.utf16.count <= 300, !P.unsafe.numericTest(text), !text.contains("@") else { return [] }
        return pattern.matches(in: text, range: NSRange(location: 0, length: text.utf16.count)).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let prefix = String(text[..<range.lowerBound])
            let suffix = String(text[range.upperBound...])
            guard !before.numericTest(prefix), !after.numericTest(suffix) else { return nil }
            let token = String(text[range])
            guard let reading = value(match, prefix, token) else { return nil }
            return Token(value: reading, template: "\(prefix)@\(suffix)", text: token)
        }
    }

    static func amounts(_ text: String) -> [Token<Int>] {
        guard !P.foreign.numericTest(text) else { return [] }
        return scan(text, pattern: P.money, before: P.amountBefore, after: P.amountAfter) { match, prefix, _ in
            guard !P.moneyContext.numericTest(prefix) || P.maybeTotal.numericTest(prefix),
                let value = cents(match, in: text, plain: false), value < 0 || !P.adjustment.numericTest(prefix)
            else { return nil }
            return value
        }
    }
    static func measures(_ text: String) -> [Token<Double>] {
        scan(text, pattern: P.quantity, before: P.numberBefore, after: P.numberAfter) { _, _, token in
            guard let reading = Double(token.replacingOccurrences(of: ",", with: "")), validShipment(reading) else {
                return nil
            }
            return reading
        }
    }

    static func containsMoney(_ raw: String, _ cents: Int) -> Bool {
        let text = compact(raw).lowercased()
        guard text.utf16.count <= 300, !P.unsafe.numericTest(text), !P.foreign.numericTest(text) else { return false }
        return text.components(separatedBy: " = ").contains { equation in
            equation.components(separatedBy: " + ").contains { part in amounts(part).contains { $0.value == cents } }
        }
    }
}
