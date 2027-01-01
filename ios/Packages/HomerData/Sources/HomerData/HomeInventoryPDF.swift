import CoreGraphics
import CoreText
import Foundation
import HomerDomain

/// US letter pages laid out with the same fonts and widths used to draw
/// them. An inventory line and its selected details stay on the same page.
public enum HomeInventoryPDF {
    @concurrent public static func prepare(_ copy: HomeCopy) async throws -> Data {
        try render(copy)
    }

    public static func render(_ copy: HomeCopy) throws -> Data {
        guard !copy.rows.isEmpty else { throw InventoryCopyError.empty }
        try Task.checkCancellation()
        let pages = try paginate(copy)
        return try LetterPaper.document(pages) { sheet, page, number in
            sheet.header(copy)
            var y: CGFloat = 162
            for line in page {
                sheet.draw(line, at: y)
                y += line.height
            }
            sheet.footer(number, count: pages.count)
        }
    }

    fileprivate struct Block {
        let item: HomeCopy.Row
        let name: [CTLine]
        let details: [CTLine]
        var height: CGFloat { 15 + CGFloat(name.count) * 18 + CGFloat(details.count) * 15 }
    }

    private static func paginate(_ copy: HomeCopy) throws -> [[Block]] {
        var page = [Block]()
        var pages = [[Block]]()
        var remaining: CGFloat = 534
        for row in copy.rows {
            try Task.checkCancellation()
            let title = try LetterPaper.wrap(row.label, width: 314, size: 12.5, bold: true)
            let details = try row.details.flatMap { try LetterPaper.wrap($0, width: 454, size: 10.75) }
            let block = Block(item: row, name: title, details: details)
            guard block.height <= 534 else { throw InventoryCopyError.layout }
            if block.height > remaining {
                pages.append(page)
                page = []
                remaining = 534
            }
            page.append(block)
            remaining -= block.height
        }
        if !page.isEmpty { pages.append(page) }
        return pages
    }
}

extension LetterPaper {
    fileprivate func header(_ copy: HomeCopy) {
        label("HOMER   /   SEATTLE", 48, 51, 10, bold: true, green: true)
        label(copy.purpose.rawValue.uppercased(), 564, 51, 10, bold: true, green: true, right: true)
        rule(64, strong: true)
        label("Home inventory", 48, 104, 31, title: true, green: true)
        label(copy.day.description, 564, 104, 12, bold: true, right: true)
        label(copy.summary, 48, 126, 11)
        label("PRIVATE COPY", 564, 126, 10, bold: true, green: true, right: true)
        label("QTY", 48, 151, 9.5, bold: true, green: true)
        label("ITEM AND SELECTED DETAILS", 100, 151, 9.5, bold: true, green: true)
        label("DELIVERY RECORD", 564, 151, 9.5, bold: true, green: true, right: true)
        rule(160, strong: true)
    }

    fileprivate func draw(_ row: HomeInventoryPDF.Block, at top: CGFloat) {
        var y = top + 19
        label(row.item.count, 48, y, 12, bold: true, green: true)
        label(row.item.receiptStatus, 564, y, 10.75, bold: row.item.damage > 0, right: true)
        for title in row.name {
            line(title, 100, y)
            y += 18
        }
        for detail in row.details {
            line(detail, 100, y)
            y += 15
        }
        rule(top + row.height)
    }

    fileprivate func footer(_ index: Int, count: Int) {
        rule(706, strong: true)
        label("Delivery reflects the household’s report at the time. A ~ marks an estimated count.", 48, 726, 10.5)
        label("Check current condition and coverage separately. Any prices are for the entire line.", 48, 742, 10.5)
        label("\(index) / \(count)", 564, 742, 10.5, bold: true, green: true, right: true)
    }
}
