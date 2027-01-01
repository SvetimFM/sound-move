import CoreGraphics
import CoreText
import Foundation
import HomerDomain

/// A private, printable record of exactly one reviewed log. There is
/// deliberately no move, contact, payment, inventory or free text input.
public enum CrewPDF {
    @concurrent public static func prepare(_ review: CrewReview) async throws -> Data {
        try render(review)
    }

    private struct Line {
        let key: [CTLine]
        let detail: [CTLine]
        let height: CGFloat
        init(_ field: CrewField) throws {
            key = try LetterPaper.wrap(field.title, width: 146, size: 11, bold: true)
            detail = try LetterPaper.wrap(field.value, width: 352, size: 10.75)
            height = 13 + CGFloat(max(key.count, detail.count)) * 15
        }
        func paint(_ sheet: LetterPaper, top: CGFloat) {
            for (n, line) in key.enumerated() { sheet.line(line, 48, top + 17 + CGFloat(n) * 15) }
            for (n, line) in detail.enumerated() { sheet.line(line, 212, top + 17 + CGFloat(n) * 15) }
            sheet.rule(top + height)
        }
    }

    public static func render(_ review: CrewReview) throws -> Data {
        guard let first = review.log.marks.first else { throw CrewError.first }
        var pages = [[Line]]()
        var page = [Line]()
        var y: CGFloat = 130
        for field in review.privateFields {
            try Task.checkCancellation()
            let line = try Line(field)
            guard line.height <= 562 else { throw InventoryCopyError.layout }
            if y + line.height > 692 {
                pages.append(page)
                page = []
                y = 130
            }
            page.append(line)
            y += line.height
        }
        if !page.isEmpty { pages.append(page) }
        return try LetterPaper.document(pages) { sheet, rows, number in
            sheet.label("HOMER   /   SEATTLE", 48, 51, 10, bold: true, green: true)
            sheet.label("PRIVATE COPY", 564, 51, 10, bold: true, green: true, right: true)
            sheet.rule(64, strong: true)
            sheet.label("Crew time", 48, 105, 31, title: true, green: true)
            sheet.label(review.log.part.label, 564, 91, 12, bold: true, right: true)
            sheet.label("Start · " + first.reading, 564, 110, 11, right: true)
            sheet.rule(128, strong: true)
            var top: CGFloat = 130
            for row in rows {
                row.paint(sheet, top: top)
                top += row.height
            }
            sheet.rule(706, strong: true)
            sheet.label(
                "Household report only. Readings use local time with the offset shown. Saved times use UTC.", 48, 725,
                10)
            sheet.label("Earlier readings are excluded. Confirm charges and payments separately.", 48, 742, 10)
            sheet.label("\(number) / \(pages.count)", 564, 742, 10.5, bold: true, green: true, right: true)
        }
    }
}
