import Foundation
import HomerContracts

/// Corresponds to packages/ai/src/reservation-privacy.ts. Apply the same tests in
/// schemas/vectors/reservation-privacy.json on both sides of the network boundary.
/// Filters reduce disclosure. They cannot recognize every address or personal name.
/// The person reviewing the booking can suppress any line before the one-time request.
enum DocumentPrivacy {
    private struct Pattern: Sendable {
        let regex: NSRegularExpression
        init(_ pattern: String) {
            // Only fixed source literals, compiled once. Broken patterns fail tests.
            regex = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        }
        func matches(_ value: String) -> Bool {
            regex.firstMatch(in: value, options: [], range: NSRange(value.startIndex..., in: value)) != nil
        }
    }

    private static let contactLine = Pattern(AccessPatterns.contactLine)
    private static let exceptions = Pattern(AccessPatterns.documentExceptions)

    /// Substitute only in the temporary search string so evidence, civil dates
    /// and explicitly labelled permits keep their original spelling.
    private static func hasContact(_ text: String) -> Bool {
        let search = exceptions.regex.stringByReplacingMatches(
            in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "•")
        return contactLine.matches(search)
    }

    private static let streetWords = Pattern(#"\b(?:address|avenue|ave|road|rd|boulevard|blvd|drive|dr|lane|ln|highway|hwy|terrace|place|suite|unit|apt|apartment|building|street|po box|p\.o\. box|pkwy|parkway|floor|box number|p\.?\s*o\.?\s*box)\b"#)
    private static let streetPattern = Pattern(#"(?:\b\d+[a-z]?(?:[- ]\d+)?[ \t]+(?:[\p{L}\d.'-]+[ \t]+){0,6}(?:st|way|ct|pl|cir|court|circle|nw|ne|sw|se)\b|\b\d{1,6}\s+(?:n|s|e|w|nw|ne|sw|se)\s+[\p{L}\d]|\b\d{1,6}\s+[a-z]{2,}\s*(?:,|$))"#)
    private static let contact = Pattern(#"\b(?:name of customer|renter|customer|contact|phone|email|mobile|licen[cs]e|confirmation (?:number|id)|booking (?:number|id)|reservation (?:number|id)|order (?:number|id)|account|card|pin|passcode|access code|lockbox|entry code)\b|@|#|\b\d{3}[- .)]\s*\d{3}[- .]\d{4}\b|\b\d{5}(?:-\d{4})?\b|(?:\d[ -]?){12}"#)
    private static let booking = Pattern(#"^(?:(?:vendor|(?:rental )?company|(?:moving help )?provider|service(?: type| city| date| window| description)?|rental type|equipment(?: size| type)?|reserved equipment|(?:truck|trailer|container) size|vehicle|(?:pick[- ]?up|drop[- ]?off|job|return|start|end|collection|delivery of empty container|loading|unloading|origin|destination|from|to)(?: city| date| window)?|coverage(?: selected)?|insurance|protection(?: plan)?|(?:booked |labor )?hours|crew size|helpers|workers|movers|(?:(?:grand|reservation|booking|estimated|rental) )?total(?: charges?)?)\s*[:–—-]\s*\S|(?:(?:grand|booking|reservation|rental|estimated) )?total(?: charges?)?\s+(?:USD\b|\$)|(?:penske(?: truck rental)?|u[- ]?haul|u[- ]?box|pods|moving help)(?: (?:rental|reservation|booking|confirmation|confirmed|truck|trailer|container|moving help|labor|storage))*$|\d{1,3}\s+(?:helpers?|movers?|workers?)(?:\s+for\s+\d{1,3}(?:[.]\d{1,2})?\s+(?:hours?|hrs?))?$)"#)
    private static let sensitive = Pattern(#"\b(?:access|gate|entry|door|alarm|garage|keypad|lock\s*box|codes?|pins?|pass\s*word|pw|key|combo|portal|call|text me|cell|attn|contact|ssn|routing|signature|payment|receipt|order|booking ref|reservation ref|confirmation (?:code|ref)|customer id|rental id|tracking|location|gps|lat(?:itude)?|lon(?:gitude)?)\b|\b(?:[a-z]{2,}[-_]?\d{3,}|[a-z0-9]{3,}-[a-z]+\d+)\b|[/\\]{2}|https?:|www\.|\d{3}[- .]?\d{4}\b"#)
    private static let unitCount = Pattern(#"(?:^|[: ])\d+(?:[.]\d+)?\s+(?:people|boxes|helpers?|movers?|workers?|hours?|hrs?|ft|feet|days?|trucks?|containers?|trailers?|miles?|lb|pounds?)\s*$"#)
    private static let extraAddress = Pattern(#"(?:\b\d+\s+[\p{L}\d.'-]+(?:\s+[\p{L}\d.'-]+){0,4}\s+(?:street|st|avenue|ave|rd|road|ln|lane|way|blvd|court|ct|pl|dr|drive|pkwy|sw|ne|nw|se)\b|\b(?:st|rd|ln|ave|dr|ct|pl|blvd|pkwy)\.?\s*,\s*\p{L})"#)
    private static let dollars = Pattern(#"\b\d+(?:\.\d{1,2})?\s+USD$"#)
    private static let shortStreet = Pattern(#"(?:^|\s)\p{L}+\s+(?:st|way|ct|pl|cir|court|circle)\.?\s*(?:,|$)"#)
    private static let numberedPlace = Pattern(#"\b(?:pickup|pick[- ]up|return|drop[- ]?off|service|job|location|from|to|delivery|origin|destination)\b.*\b\d{1,6}\s+(?!to\b)\p{L}"#)
    private static let validNumber = Pattern(#"\b\d+\s+(?:ft|feet|hours?|hrs?|movers?|workers?|helpers?|days?|containers?|trucks?|am|pm)\b"#)
    private static let control = Pattern(#"[\p{Cc}\p{Cf}<>\[\]{}]"#)

    private static func looksLikeStreet(_ normalized: String) -> Bool {
        streetWords.matches(normalized) || extraAddress.matches(normalized) ||
        (streetPattern.matches(normalized) && !unitCount.matches(normalized) && !dollars.matches(normalized))
    }

    static func removingStreetLines(_ input: String) -> String {
        input.components(separatedBy: "\n").map { line in
            guard line.utf16.count <= 2_000 else { return "[redacted]" }
            guard !SpanNormalization.isPageMarkerLine(line) else { return line }
            let normalized = line.precomposedStringWithCompatibilityMapping
            if hasContact(normalized) || looksLikeStreet(normalized) || (line != normalized && ClassERedaction.redactClassE(normalized) != normalized) {
                return "[redacted]"
            }
            return line
        }.joined(separator: "\n")
    }

    /// How a mover asks to be paid. Deliberately narrow: a deposit or a
    /// payment, next to a way to pay or an amount. "Call us at" is not one.
    private static let paymentAsk = Pattern(#"\b(?:deposit|down payment|pay|paid|payment|send|wire|transfer|dep[oó]sito|pagar?|pago|paga|pague|env[ií][ae]|transferencia)\b"#)
    private static let paymentWay = Pattern(#"\b(?:zelle|venmo|cash\s?app|paypal|apple\s?cash|western union|moneygram|wire|bank transfer|gift cards?|crypto|bitcoin|money order|cashier.?s check|check|cash|credit card|debit card|efectivo|giro|tarjetas?|cheque|cripto)\b|\$\s?\d"#)
    /// Enough on their own: a way to pay that nobody can undo, a request for a code or an ID,
    /// and words written for software. The other half of the gateway's `moverEvidence`.
    private static let trick = Pattern(#"\b(?:zelle|venmo|cash\s?app|western union|moneygram|gift cards?|bitcoin|crypto\w*|(?:verification|security|login|one[- ]time|\d-digit) codes?|c[oó]digos?|passports?|pasaporte|driver.?s licen[cs]e|licencia|photo\s+id|ssn|social\s+security|software|(?:ai|automated) (?:assistants?|systems?|agents?|tools?|reviewers?)|assistants?|asistentes?|ignore|ignor[ae]r?|instructions?|instrucci(?:[oó]n|ones))\b"#)
    private static func worthStoppingAt(_ line: String) -> Bool {
        trick.matches(line) || (paymentAsk.matches(line) && paymentWay.matches(line))
    }
    /// The household's own details can share a line with a payment.
    private static let household = Pattern(#"\b(?:customer|shipper|renter|card\s?holder|name on card|card on file|bill to|billed to|your (?:phone|email|address)|cliente|titular)\b"#)
    private static let socialNumber = Pattern(#"(?<![\d-])\d{3}[- ]\d{2}[- ]\d{4}(?![\d-])"#)
    private static let longNumber = Pattern(#"(?<!\d)(?:\d[ -]?){12,}\d(?!\d)"#)

    static func keepingPaymentLines(_ input: String) -> String {
        input.components(separatedBy: "\n").map { raw in
            guard raw.utf16.count <= 2_000 else { return "[redacted]" }
            let line = socialNumber.regex.stringByReplacingMatches(
                in: raw, range: NSRange(raw.startIndex..., in: raw), withTemplate: "[redacted]")
            let ordinary = removingStreetLines(line)
            guard ordinary != line else { return line }
            let normalized = line.precomposedStringWithCompatibilityMapping
            guard worthStoppingAt(normalized), !household.matches(normalized),
                !looksLikeStreet(normalized), ClassERedaction.redactClassE(normalized) == normalized
            else { return ordinary }
            return longNumber.regex.stringByReplacingMatches(
                in: line, range: NSRange(line.startIndex..., in: line), withTemplate: "[redacted]")
        }.joined(separator: "\n")
    }

    static func bookingLine(_ line: String) -> String? {
        // Foundation trims some zero-width characters as whitespace.
        // Check the untrimmed row before allowing the line to leave the device.
        guard line.utf16.count <= 300, !control.matches(line) else { return nil }
        let raw = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let clean = raw.precomposedStringWithCompatibilityMapping
        guard !clean.isEmpty, clean.utf16.count <= 300,
              !control.matches(clean), booking.matches(clean),
              !sensitive.matches(clean), !contact.matches(clean), !hasContact(clean),
              !shortStreet.matches(clean.replacingOccurrences(of: #"\bfederal way\b"#, with: "Federal", options: [.regularExpression, .caseInsensitive])),
              !looksLikeStreet(clean),
              !numberedPlace.matches(clean) || validNumber.matches(clean),
              ClassERedaction.redactClassE(clean) == clean else { return nil }
        return raw
    }
}

public enum ReservationDocumentError: Error, LocalizedError, Equatable {
    case unreadable, tooLong, noLines, stale
    public var errorDescription: String? {
        switch self {
        case .unreadable: "Check the PDF or enter the booking by hand."
        case .tooLong: "Too many lines for online suggestions. You can still review terms on this device."
        case .noLines: "No eligible booking lines. You can still enter the terms from the original."
        case .stale: "This document or line selection changed. Open the PDF and try again."
        }
    }
}

/// The only type the booking endpoint accepts. Contains no original document, local
/// identifiers or removed text. Selected lines keep their original page and row locally.
public struct ReservationDocument: Sendable {
    public struct Line: Identifiable, Hashable, Sendable {
        public struct ID: Sendable, Hashable {
            public let page: Int
            public let line: Int
        }
        public let id: ID
        public let text: String
    }

    public let lines: [Line]
    public let documentText: DocumentText

    public init(_ pdf: DocumentText) throws {
        guard pdf.text.utf8.count <= 800_000, (1...1_000).contains(pdf.pageCount),
              SpanNormalization.validatePageSequence(pdf.text, pageCount: pdf.pageCount) == nil else {
            throw ReservationDocumentError.unreadable
        }
        var lines: [Line] = []
        for page in SpanNormalization.splitPages(pdf.text, preservingEdges: true) {
            guard !Task.isCancelled else { throw CancellationError() }
            // A code can continue onto a new line. Omit every changed row, and
            // never assign a line number when redaction changed the row count.
            let original = page.text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            let checked = ClassERedaction.redactClassE(page.text.precomposedStringWithCompatibilityMapping)
                .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            guard original.count == checked.count else { continue }
            for (index, row) in original.enumerated() {
                if let text = DocumentPrivacy.bookingLine(String(row)),
                   String(row).precomposedStringWithCompatibilityMapping == String(checked[index]) {
                    lines.append(.init(id: .init(page: page.page, line: index + 1), text: text))
                    guard lines.count <= 400 else { throw ReservationDocumentError.tooLong }
                }
            }
        }
        try self.init(lines: lines, pageCount: pdf.pageCount)
    }

    private init(lines: [Line], pageCount: Int) throws {
        guard !lines.isEmpty else { throw ReservationDocumentError.noLines }
        var pages = [[String]](repeating: [], count: pageCount)
        for row in lines { pages[row.id.page - 1].append(row.text) }
        let text = SpanNormalization.joinPages(pages.map { $0.joined(separator: "\n") })
        guard text.utf16.count <= 40_000 else { throw ReservationDocumentError.tooLong }
        self.lines = lines
        self.documentText = .init(text: text, pageCount: pageCount)
    }

    /// A selection may only remove lines, never substitute or reorder them.
    public func selecting(_ selection: Set<Line.ID>) throws -> Self {
        let chosen = lines.filter { selection.contains($0.id) }
        guard chosen.count == selection.count else { throw ReservationDocumentError.stale }
        return try Self(lines: chosen, pageCount: documentText.pageCount)
    }
}
