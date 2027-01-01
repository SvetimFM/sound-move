import Foundation

/// Value-in-quote matching, ported from `packages/ai/src/verifiers/value-match.ts` so the app's
/// on-device span re-verification (`QuoteSpanVerification`) agrees with the gateway's.
/// `schemas/vectors/value-quote-match.json` is the shared contract every function here satisfies.
///
/// A quote can be verbatim-present on its stated page and still not actually support the fact
/// it's attached to - these checks catch that: given the fact's own typed value, does a
/// reasonable textual rendering of that value actually appear inside the candidate quote?
/// Deliberately permissive about *formatting* and strict about the *value* itself.
public enum ValueQuoteMatch {
    public static func quoteContainsAmountCents(_ quote: String, _ amountCents: Int) -> Bool {
        QuoteNumbers.containsMoney(quote, amountCents)
    }

    public static func quoteContainsNumber(_ quote: String, _ value: Double) -> Bool {
        QuoteNumbers.measures(QuoteNumbers.compact(quote).lowercased()).contains { $0.value == value }
    }

    private static let monthNames = [
        "january", "february", "march", "april", "may", "june",
        "july", "august", "september", "october", "november", "december",
    ]

    /// A full month name, or an exact 3-letter abbreviation of one ("jan", "may", "jun", ...) -
    /// never a loose prefix match ("Mayor" is not "May").
    private static func monthIndex(fromName token: String) -> Int? {
        let lower = token.lowercased()
        if let full = monthNames.firstIndex(of: lower) { return full }
        guard lower.count == 3 else { return nil }
        return monthNames.firstIndex { $0.hasPrefix(lower) }
    }

    // ASCII-only word-boundary handling (item A4), in place of `\b` throughout this file: a
    // trailing `(?!...)` lookahead for the *end* boundary (Swift's `Regex` supports lookahead).
    //
    // Fix round 2 item 2 ("apply the same boundary fix to ValueQuoteMatch.swift"): the *start*
    // boundary used to be checked in code, after the regex engine had already found a match for
    // the rest of the pattern, via `isPrecededByAsciiWordCharacter` - rejecting a match that way
    // (returning early with `continue`) skips the engine past the *entire* rejected span, since
    // `quote.matches(of:)` already found its non-overlapping matches before this loop ever runs
    // and nothing here can make it re-scan from partway through one. A real, validly-boundaried
    // date hiding just past the start of a rejected match (the same shape of bug ClassERedaction
    // had) would never be tried. Each pattern below now captures the start boundary itself -
    // `wordStartCaptured` (`(^|[^A-Za-z0-9_])`, the standard stand-in for a leading `\b` with no
    // lookbehind) - as its own group 1, so the regex engine's own leftmost search already skips
    // an invalid starting position on its own, the same way plain substring scanning would.
    // Every other group below shifts up by one to make room for it; the boundary's own captured
    // text is never read here (unlike `ClassERedaction`, nothing is replaced in this file, so
    // there is nothing to "put back" - the capture only exists to make the engine enforce it).
    private static let wordEnd = #"(?![A-Za-z0-9_])"#
    private static let wordStartCaptured = #"(^|[^A-Za-z0-9_])"#

    // "June 17, 2027", "Jun 17, 2027" or "Jun 17" (year optional). Groups: 1 = leading boundary,
    // 2 = month, 3 = day, 4 = year?.
    nonisolated(unsafe) private static let monthNameDate = try! Regex(
        wordStartCaptured + #"([A-Za-z]{3,9})\.?\s+([0-9]{1,2})(?:st|nd|rd|th)?(?:,?\s+([0-9]{4}))?"# + wordEnd
    )
    // A compact range sharing one month name for both ends - "June 17-19" or "June 17-19, 2027".
    // Groups: 1 = leading boundary, 2 = month, 3 = day1, 4 = day2, 5 = year?.
    nonisolated(unsafe) private static let monthNameDayRange = try! Regex(
        wordStartCaptured
            + #"([A-Za-z]{3,9})\.?\s+([0-9]{1,2})(?:st|nd|rd|th)?\s*-\s*([0-9]{1,2})(?:st|nd|rd|th)?(?:,?\s+([0-9]{4}))?"#
            + wordEnd
    )
    // "6/17/2027" or "6/17/27". Groups: 1 = leading boundary, 2 = month, 3 = day, 4 = year
    // (2-4 digit).
    nonisolated(unsafe) private static let numericSlashDate = try! Regex(
        wordStartCaptured + #"([0-9]{1,2})/([0-9]{1,2})/([0-9]{2,4})"# + wordEnd
    )
    // A compact numeric range with no year - "6/17-6/19" - optionally with a shared trailing
    // year ("6/17-6/19/2027"). Groups: 1 = leading boundary, 2 = month1, 3 = day1, 4 = month2,
    // 5 = day2, 6 = year?.
    nonisolated(unsafe) private static let numericSlashDayRange = try! Regex(
        wordStartCaptured + #"([0-9]{1,2})/([0-9]{1,2})\s*-\s*([0-9]{1,2})/([0-9]{1,2})(?:/([0-9]{2,4}))?"# + wordEnd
    )

    private static func twoDigitYearToFour(_ twoDigit: Int) -> Int {
        twoDigit >= 70 ? 1900 + twoDigit : 2000 + twoDigit
    }

    /// Whether `matchedYear` (from a quote's date token, or `nil` when that token stated no year
    /// at all) supports `year` (the fact's own stated year). An explicit year must match exactly;
    /// a quote that omits the year falls back to the fact's year appearing anywhere on the same
    /// page.
    private static func yearIsSupported(_ matchedYear: Int?, year: Int, pageText: String) -> Bool {
        if let matchedYear { return matchedYear == year }
        return pageText.contains(String(year))
    }

    /// Whether `quote` contains `isoDate` (`YYYY-MM-DD`) spelled out in a common US format: a
    /// full or abbreviated month name plus day (year optional, falling back to `pageText`),
    /// `M/D/YYYY` / `M/D/YY`, or either end of a compact range ("June 17-19", "6/17-6/19") that
    /// shares one month/day token across both ends. `pageText` is the full (normalized) text of
    /// the page the quote was cited from, used only for the year fallback.
    public static func quoteContainsDate(_ quote: String, _ isoDate: String, _ pageText: String) -> Bool {
        let parts = isoDate.split(separator: "-")
        guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else {
            return false
        }

        for match in quote.matches(of: monthNameDate) {
            guard let monthToken = match.output[2].substring, let monthIndex = monthIndex(fromName: String(monthToken))
            else { continue }
            guard let dayToken = match.output[3].substring, let matchedDay = Int(dayToken) else { continue }
            let matchedYear = match.output[4].substring.flatMap { Int($0) }
            if monthIndex + 1 == month, matchedDay == day, yearIsSupported(matchedYear, year: year, pageText: pageText) {
                return true
            }
        }

        for match in quote.matches(of: monthNameDayRange) {
            guard let monthToken = match.output[2].substring, let monthIndex = monthIndex(fromName: String(monthToken))
            else { continue }
            guard let day1Token = match.output[3].substring, let day1 = Int(day1Token) else { continue }
            guard let day2Token = match.output[4].substring, let day2 = Int(day2Token) else { continue }
            let matchedYear = match.output[5].substring.flatMap { Int($0) }
            if monthIndex + 1 == month, (day1 == day || day2 == day),
                yearIsSupported(matchedYear, year: year, pageText: pageText)
            {
                return true
            }
        }

        for match in quote.matches(of: numericSlashDate) {
            guard let monthToken = match.output[2].substring, let matchedMonth = Int(monthToken) else { continue }
            guard let dayToken = match.output[3].substring, let matchedDay = Int(dayToken) else { continue }
            guard let yearToken = match.output[4].substring else { continue }
            let matchedYear = yearToken.count == 2 ? twoDigitYearToFour(Int(yearToken) ?? 0) : (Int(yearToken) ?? -1)
            if matchedMonth == month, matchedDay == day, matchedYear == year { return true }
        }

        for match in quote.matches(of: numericSlashDayRange) {
            guard let month1Token = match.output[2].substring, let month1 = Int(month1Token) else { continue }
            guard let day1Token = match.output[3].substring, let day1 = Int(day1Token) else { continue }
            guard let month2Token = match.output[4].substring, let month2 = Int(month2Token) else { continue }
            guard let day2Token = match.output[5].substring, let day2 = Int(day2Token) else { continue }
            let matchedYear: Int? = match.output[6].substring.map { token in
                token.count == 2 ? twoDigitYearToFour(Int(token) ?? 0) : (Int(token) ?? -1)
            }
            let matchesEnd1 = month1 == month && day1 == day
            let matchesEnd2 = month2 == month && day2 == day
            if (matchesEnd1 || matchesEnd2), yearIsSupported(matchedYear, year: year, pageText: pageText) {
                return true
            }
        }

        return false
    }

    // A maximal run of digits - finds the exact identifier a quote states, regardless of
    // surrounding punctuation ("MC-998877", "USDOT# 7654321").
    nonisolated(unsafe) private static let digitRun = try! Regex(#"[0-9]+"#)
    nonisolated(unsafe) private static let nonDigit = try! Regex(#"[^0-9]"#)

    /// Whether `quote` contains the *exact* digit sequence of `statedValue` as its own maximal
    /// digit run - not merely as a substring of a longer run. Punctuation in either `statedValue`
    /// or `quote` is ignored; only the digits themselves are compared.
    public static func quoteContainsExactDigits(_ quote: String, _ statedValue: String) -> Bool {
        let statedDigits = statedValue.replacing(nonDigit, with: "")
        guard !statedDigits.isEmpty else { return false }
        for match in quote.matches(of: digitRun) {
            if let token = match.output[0].substring, String(token) == statedDigits { return true }
        }
        return false
    }

    /// Whether `quote` contains `statedValue` (e.g. a vendor name), both normalized to a
    /// case-insensitive, whitespace-collapsed-by-the-caller form first.
    public static func quoteContainsText(_ quote: String, _ statedValue: String) -> Bool {
        let needle = statedValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return false }
        return quote.lowercased().contains(needle)
    }
}
