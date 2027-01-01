import Foundation

/// Best-effort detection of a building or entry credential near a recognizable
/// label. Keep all matches on the device. This is not a general PII scrubber.
/// The same patterns run in the standalone guide and in packages/ai, with
/// shared positive and negative examples in schemas/vectors/class-e-redaction.json.
public enum ClassERedaction {
    // These are fixed generated literals. No user input becomes a pattern.
    private static let rules = [AccessPatterns.before, AccessPatterns.labeled].map {
        try! NSRegularExpression(pattern: $0, options: [.caseInsensitive])
    }
    private static let token = try! NSRegularExpression(pattern: AccessPatterns.token, options: [.caseInsensitive])
    private static let hidden = try! NSRegularExpression(pattern: AccessPatterns.hidden)

    /// Match compatibility forms and digits split by invisible formatting.
    /// If no value was recognized, retain the exact original spelling.
    public static func redactClassE(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        let canonical = text.precomposedStringWithCompatibilityMapping
        let normalized = hidden.stringByReplacingMatches(
            in: canonical, range: NSRange(location: 0, length: canonical.utf16.count), withTemplate: "")
        var result = normalized
        for rule in rules {
            let source = result as NSString
            var parts = ""
            var cursor = 0
            for hit in rule.matches(in: result, range: NSRange(location: 0, length: source.length)) {
                // Only capture 2 is the value list. Capture 1, punctuation,
                // text between hits and page separators stay in their order.
                let range = hit.range(at: 2)
                let values = source.substring(with: range)
                parts += source.substring(with: NSRange(location: cursor, length: range.location - cursor))
                parts += token.stringByReplacingMatches(in: values, range: NSRange(location: 0, length: range.length),
                                                        withTemplate: "[REDACTED]")
                cursor = NSMaxRange(range)
            }
            if cursor > 0 { result = parts + source.substring(from: cursor) }
        }
        return result == normalized ? text : result
    }

    /// A recognition failure or unsafe edit must not silently change what
    /// will be shared. Offer the unmodified draft back for correction.
    public static func canShareDraft(_ text: String) -> Bool {
        guard text.utf8.count <= 800_000,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !text.unicodeScalars.contains(where: { scalar in
                  (scalar.properties.generalCategory == .control && ![9, 10, 13].contains(scalar.value))
                  || (0x202a...0x202e).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value)
              }) else { return false }
        return redactClassE(text) == text
    }
}
