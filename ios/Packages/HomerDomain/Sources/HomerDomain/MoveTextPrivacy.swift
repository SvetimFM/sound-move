import Foundation

/// Narrow fields that can enter a request or later become a company
/// identifier. A household's private street and its notes are separate.
/// This is a guard against common paste errors, not proof of identity.
enum MoveTextPrivacy {
    private static let contact = try! NSRegularExpression(pattern: AccessPatterns.contact, options: .caseInsensitive)
    private static let permit = try! NSRegularExpression(pattern: AccessPatterns.permit, options: .caseInsensitive)
    private static let place = try! NSRegularExpression(pattern: AccessPatterns.placeName)
    private static let street = try! NSRegularExpression(pattern: AccessPatterns.excludedCity, options: .caseInsensitive)

    static func publicField(_ value: String?, registration: Bool = false) -> Bool {
        guard let value else { return true }
        let text = value.precomposedStringWithCompatibilityMapping
        let range = NSRange(text.startIndex..., in: text)
        if registration, permit.rangeOfFirstMatch(in: text, range: range) == range, !text.isEmpty { return true }
        return contact.firstMatch(in: text, range: range) == nil
    }

    static func city(_ value: String) -> Bool {
        guard value.utf16.count <= 240, !value.contains(where: \.isNewline) else { return false }
        let text = value.precomposedStringWithCompatibilityMapping
        let range = NSRange(text.startIndex..., in: text)
        return !text.isEmpty && place.rangeOfFirstMatch(in: text, range: range) == range &&
            street.firstMatch(in: text, range: range) == nil
    }
}
