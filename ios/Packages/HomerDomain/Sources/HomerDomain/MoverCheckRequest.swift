import Foundation
import HomerContracts

/// One explicit request to have Homer check a mover's paperwork. The text
/// that leaves the device is redacted here, so no caller can skip it. The
/// original stays in memory only, to compare its phone numbers and company
/// name with the federal record on this device.
public struct MoverCheckRequest: Identifiable, Sendable {
    public enum Source: Equatable, Sendable {
        case pasted, pdf, photo, number
        case practice(PracticePaper)
        /// A saved copy in the household. The permit checks it is still there.
        case quote(document: UUID, household: UUID, sha256: String)
    }

    public enum Issue: Error, Equatable, Sendable { case empty, tooLong, number }

    /// Longer than any real estimate. The gateway keeps its own limit.
    public static let maximumCharacters = 60_000
    /// Set on the gateway too: the largest deposit practice may hold.
    public static let practiceDepositLimit = 50_000

    public let id: UUID
    public let source: Source
    public let paper: RedactedDocumentText
    public let usdot: String?
    public let gullible: Bool
    public private(set) var approvedDepositCents: Int?
    private let original: String

    public init(_ document: DocumentText, source: Source, usdot typed: String = "", gullible: Bool = false,
                id: UUID = UUID()) throws {
        guard document.text.count <= Self.maximumCharacters else { throw Issue.tooLong }
        guard !SpanNormalization.splitPages(document.text).allSatisfy(\.text.isEmpty) else { throw Issue.empty }
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        let number = Self.usdot(typed)
        guard trimmed.isEmpty || number != nil else { throw Issue.number }
        self.id = id
        self.source = source
        self.usdot = number
        original = document.text
        paper = ClassERedaction.redactMoverPaper(document)
        if case .practice = source { self.gullible = gullible } else { self.gullible = false }
    }

    /// Text somebody pasted. Any line shaped like a page marker is dropped,
    /// so the paperwork can't forge a page of its own.
    public init(pasted text: String, usdot: String = "") throws {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n").filter { !SpanNormalization.isPageMarkerLine($0) }
        let page = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !page.isEmpty else { throw Issue.empty }
        try self.init(DocumentText(text: SpanNormalization.joinPages([page]), pageCount: 1), source: .pasted, usdot: usdot)
    }

    /// Only a number. The paper is that number and nothing else.
    public init(number typed: String) throws {
        guard let number = Self.usdot(typed) else { throw Issue.number }
        try self.init(DocumentText(text: SpanNormalization.joinPages(["USDOT " + number]), pageCount: 1),
                      source: .number, usdot: number)
    }

    public init(practice paper: PracticePaper, gullible: Bool) throws {
        try self.init(paper.document, source: .practice(paper), gullible: gullible)
    }

    /// The person's own yes, for the made-up mover only. A new check.
    public func approving(cents: Int) -> MoverCheckRequest? {
        guard practice, (1...Self.practiceDepositLimit).contains(cents),
              var next = try? again(usdot: usdot ?? "") else { return nil }
        next.approvedDepositCents = cents
        return next
    }

    /// The same paper with the number somebody found later. A new check.
    public func adding(usdot typed: String) throws -> MoverCheckRequest {
        guard Self.usdot(typed) != nil else { throw Issue.number }
        return try again(usdot: typed)
    }

    private func again(usdot: String) throws -> MoverCheckRequest {
        try .init(DocumentText(text: original, pageCount: paper.pageCount), source: source, usdot: usdot, gullible: gullible)
    }

    public var practice: Bool { if case .practice = source { true } else { false } }
    public var numberOnly: Bool { source == .number }

    public var input: MoverCheckInput {
        MoverCheckInput(document: paper.documentText, usdot: usdot, practice: practice, gullible: gullible,
                        approvedDepositCents: practice ? approvedDepositCents : nil)
    }

    /// Digits only, as FMCSA writes it. Accepts "USDOT 1234567" and "DOT# 1234567".
    public static func usdot(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let match = text.wholeMatch(of: /(?:US\s?)?(?:DOT)?\s*(?:NO\.?|NUMBER|#|:)?\s*([0-9]{1,8})/),
              match.output.1.contains(where: { $0 != "0" }) else { return nil }
        return String(match.output.1)
    }

    // MARK: - What stays behind

    /// Lines the phone kept back before sending, for the "taken out" row.
    public var withheldLines: Int {
        let sent = paper.text.components(separatedBy: "\n")
        let whole = original.components(separatedBy: "\n")
        guard sent.count == whole.count else { return 0 }
        return zip(whole, sent).count { $0 != $1 }
    }

    public var pages: [SpanNormalization.PageSlice] { SpanNormalization.splitPages(paper.text) }
    public var lineCount: Int {
        pages.reduce(0) { $0 + $1.text.split(separator: "\n").count { !$0.allSatisfy(\.isWhitespace) } }
    }

    /// Ten-digit US numbers printed on the paper, without the country code.
    /// Never sent for comparison and never offered as a number to call.
    var phonesOnPaper: Set<String> {
        let text = original as NSString
        return Set(Self.phone.matches(in: original, range: NSRange(location: 0, length: text.length)).map { hit in
            (1...3).map { text.substring(with: hit.range(at: $0)) }.joined()
        })
    }
    private static let phone = try! NSRegularExpression(
        pattern: #"(?<![0-9])(?:\+?1[\s.-]?)?\(?([2-9][0-9]{2})\)?[\s.-]{0,2}([2-9][0-9]{2})[\s.-]?([0-9]{4})(?![0-9])"#)

    /// Whether any of these registered names is printed on the paper,
    /// ignoring case, punctuation and the legal ending.
    func shows(names: [String?]) -> Bool {
        let page = Self.plainName(original)
        return names.compactMap { $0 }.contains { name in
            let plain = Self.plainName(name)
            return !plain.isEmpty && (" " + page + " ").contains(" " + plain + " ")
        }
    }

    private static let endings: Set<String> = ["LLC", "INC", "CORP", "CO", "LTD", "LP", "LLP", "INCORPORATED", "CORPORATION", "COMPANY"]
    private static func plainName(_ raw: String) -> String {
        raw.uppercased().replacingOccurrences(of: "&", with: " AND ")
            .replacingOccurrences(of: "L.L.C.", with: "LLC")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init).filter { !endings.contains($0) }.joined(separator: " ")
    }
}

/// A verified place in the paperwork Homer read.
public struct MoverPassage: Hashable, Identifiable, Sendable {
    public let page: Int
    public let quote: String
    public var id: String { "\(page)-\(quote)" }

    /// Nil unless the words are really on that page. The gateway checks the
    /// same thing. The phone checks again, against the text it sent.
    init?(_ span: Span?, in request: MoverCheckRequest) {
        guard let span, let slice = request.pages.first(where: { $0.page == span.page }) else { return nil }
        let quote = SpanNormalization.normalizeSpanText(span.quote)
        guard !quote.isEmpty, SpanNormalization.normalizeSpanText(slice.text).contains(quote) else { return nil }
        page = span.page
        self.quote = quote
    }

    /// Where the passage sits in the page as printed, across line breaks.
    public func range(in text: String) -> Range<String.Index>? {
        let words = quote.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }
        let flexible = words.joined(separator: #"\s+"#)
            .replacingOccurrences(of: #"\-"#, with: "-").replacingOccurrences(of: "-", with: "[-–—]")
            .replacingOccurrences(of: "'", with: "['‘’‚‛]").replacingOccurrences(of: "\"", with: "[\"“”„‟]")
        guard let regex = try? NSRegularExpression(pattern: flexible),
              let hit = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return Range(hit.range, in: text)
    }
}
