import Foundation
import HomerContracts

/// A price, date or count can be contradicted outside its cited page. The text
/// layer alone cannot rule that out. Keep the size and outcome of the check,
/// never images, OCR text, or the contents of unrelated pages.
public struct QuotePageReview: Sendable, Hashable, Codable {
    public static let pageLimit = 24
    public static let textLimit = 200_000
    public let count: Int
    public let complete: Bool

    /// Check ordinary citations first so a long or unreadable attachment
    /// doesn't deny a resident information that only needs one page.
    public static func order(_ checks: [FactSpanCheck], pageCount: Int) -> [Int] {
        guard (1...1000).contains(pageCount) else { return [] }
        var direct = Set<Int>()
        var shared = Set<Int>()
        for check in checks where check.verified {
            guard let page = check.page, (1...pageCount).contains(page) else { continue }
            if CommitPolicy.isFigure(check.factPath) || check.factPath.hasPrefix("inventory[")
                || ScheduleCitation.paths.contains(check.factPath)
            {
                shared.insert(page)
            } else {
                direct.insert(page)
            }
        }
        let first = direct.sorted()
        guard !shared.isEmpty, pageCount <= pageLimit else { return Array(first.prefix(pageLimit)) }
        let rest = (1...pageCount).filter { !direct.contains($0) && !shared.contains($0) }
        return first + shared.subtracting(direct).sorted() + rest
    }

    static func ordered(_ pages: [SpanNormalization.PageSlice]) -> Bool {
        (1...1000).contains(pages.count) && pages.enumerated().allSatisfy { $0.offset + 1 == $0.element.page }
    }

    static func covers(_ pages: [SpanNormalization.PageSlice], ocr: [Int: String]) -> Bool {
        guard pages.count <= pageLimit, pages.count == ocr.count, ordered(pages) else { return false }
        var remaining = textLimit
        for page in pages {
            guard let text = ocr[page.page], text.utf16.count <= remaining,
                text.rangeOfCharacter(from: .alphanumerics) != nil
            else { return false }
            remaining -= text.utf16.count
        }
        return true
    }

    init?(pages: [SpanNormalization.PageSlice], ocr: [Int: String]?) {
        guard let ocr, Self.ordered(pages) else { return nil }
        count = pages.count
        complete = Self.covers(pages, ocr: ocr)
    }

    init?(count: Int, complete: Bool) {
        guard (1...1000).contains(count), !complete || count <= Self.pageLimit else { return nil }
        self.count = count
        self.complete = complete
    }

    var description: String { "PDF \(count) \(complete ? "checked" : "partial")" }

    init?(_ value: String) {
        let parts = value.split(separator: " ")
        guard parts.count == 3, let count = Int(parts[1]) else { return nil }
        self.init(count: count, complete: parts[2] == "checked")
        guard description == value else { return nil }
    }
}
