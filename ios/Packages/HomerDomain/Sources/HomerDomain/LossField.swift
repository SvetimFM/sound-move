import Foundation
import HomerContracts

/// Deliberately small, single-line fields shared with the offline worksheet.
/// These checks catch common mistakes. They do not determine whether a
/// shipment belongs to someone, what is owed or who the carrier really is.
public enum LossField {
    private static let hidden = try! NSRegularExpression(pattern: LossWords.unreadable)
    private static let letters = try! NSRegularExpression(pattern: LossWords.hasText)
    private static let avoid = try! NSRegularExpression(pattern: LossWords.avoid, options: [.caseInsensitive])
    private static let contacts = try! NSRegularExpression(
        pattern: AccessPatterns.walkContact, options: [.caseInsensitive])
    private static let longNumber = try! NSRegularExpression(pattern: LossWords.tooManyDigits)
    private static let riskyID = try! NSRegularExpression(pattern: LossWords.riskyID)
    private static let identifier = try! NSRegularExpression(pattern: LossWords.idText)

    private static func matches(_ pattern: NSRegularExpression, _ value: String) -> Bool {
        pattern.firstMatch(in: value, range: NSRange(location: 0, length: value.utf16.count)) != nil
    }
    static func key(_ value: String) -> String {
        value.decomposedStringWithCompatibilityMapping.lowercased()
            .replacingOccurrences(of: #"[^\p{L}\p{Nd}]"#, with: "", options: .regularExpression)
    }
    static func sameCarrier(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces).precomposedStringWithCompatibilityMapping.lowercased()
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }
    public static func clean(_ field: LossWords.Key, _ value: String?) -> String? {
        guard let value, !value.isEmpty, value.utf16.count <= LossWords.length(field),
            !matches(hidden, value)
        else { return nil }
        let literal = value.trimmingCharacters(in: .whitespaces)
        let flat = literal.precomposedStringWithCompatibilityMapping
            .replacingOccurrences(of: #"[\p{Pd}_]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        guard !literal.isEmpty, !flat.isEmpty, !matches(hidden, flat),
            ClassERedaction.redactClassE(literal) == literal, ClassERedaction.redactClassE(flat) == flat,
            !matches(contacts, flat), !matches(avoid, flat),
            !matches(avoid, flat.replacingOccurrences(of: #"[./]"#, with: " ", options: .regularExpression)),
            !literal.contains("//"), !flat.contains("//")
        else { return nil }
        if field == .reference {
            let safeDigits = flat.replacingOccurrences(of: #"[0-9]+"#, with: "1", options: .regularExpression)
            guard matches(identifier, literal), MoveTextPrivacy.publicField(safeDigits),
                literal.range(of: #"[A-Za-z1-9]"#, options: .regularExpression) != nil,
                !matches(riskyID, literal)
            else { return nil }
            return literal
        }
        guard matches(letters, flat), MoveTextPrivacy.publicField(literal), MoveTextPrivacy.publicField(flat),
            !matches(longNumber, flat)
        else { return nil }
        return literal
    }
    public static func cents(_ raw: String) -> Int? {
        guard raw.utf16.count <= 24,
            !matches(hidden, raw.replacingOccurrences(of: #"^ *\$"#, with: "", options: .regularExpression)),
            let money = try? MoveMoney.parse(raw), money.amountCents > 0
        else { return nil }
        return money.amountCents
    }
    public static func count(_ raw: String) -> Int? {
        guard raw.utf8.count <= 3, raw.range(of: #"^(0|[1-9][0-9]{0,2})\z"#, options: .regularExpression) != nil else {
            return nil
        }
        return Int(raw)
    }
    public static func day(_ value: CalendarDate) -> String {
        String(format: "%04d-%02d-%02d", value.year, value.month, value.day)
    }
    static func valid(_ value: String) -> Bool {
        guard value.utf8.count == 10,
            value.range(of: #"^(19|20|21)[0-9]{2}-[0-9]{2}-[0-9]{2}$"#, options: .regularExpression) != nil
        else { return false }
        let parts = value.split(separator: "-").compactMap { Int($0) }
        return parts.count == 3 && CalendarDateMath.isReal(.init(year: parts[0], month: parts[1], day: parts[2]))
    }
}

public struct LossProblem: Error, Equatable, Sendable {
    public let reason: LossWords.Key
    public let field: LossWords.Key?
    public let line: UUID?
    public init(_ reason: LossWords.Key, _ field: LossWords.Key? = nil, line: UUID? = nil) {
        self.reason = reason
        self.field = field
        self.line = line
    }
    public func message(_ words: LossWords) -> String {
        [field.map { words[$0] }, words[reason]].compactMap { $0 }.joined(separator: " · ")
    }
}
