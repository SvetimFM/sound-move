import CoreGraphics
import CoreText
import Foundation
import HomerDomain

/// A task is an indivisible block. Every room heading travels with at
/// least its first carton and is repeated if a room crosses a page.
public enum CrewHandoutPDF {
    @concurrent public static func prepare(_ copy: CrewHandout) async throws -> Data {
        try render(copy)
    }

    private struct Block {
        let title: [CTLine]
        let details: [CTLine]
        let group: Bool
        var height: CGFloat {
            (group ? 20 : 19) * CGFloat(title.count) + CGFloat(details.count) * 16 + (group ? 13 : 16)
        }
        init(heading: String) throws {
            group = true
            title = try LetterPaper.wrap(heading, width: 490, size: 13, bold: true)
            details = []
        }
        init(row: CrewHandout.Row) throws {
            group = false
            title = try LetterPaper.wrap(row.title, width: 503, size: 12.5, bold: true)
            details = try row.details.flatMap { try LetterPaper.wrap($0, width: 489, size: 11) }
        }
        func paint(_ paper: LetterPaper, top: CGFloat) {
            if group {
                paper.cg.setFillColor(CGColor(red: 0.90, green: 0.94, blue: 0.92, alpha: 1))
                paper.cg.fill(CGRect(x: 48, y: 792 - top - height + 4, width: 516, height: height - 4))
            } else {
                paper.rule(top + height - 3)
            }
            var cursor = top + (group ? 19 : 16)
            for line in title {
                paper.line(line, group ? 60 : 54, cursor)
                cursor += group ? 20 : 19
            }
            for line in details {
                paper.line(line, 70, cursor - 1)
                cursor += 16
            }
        }
    }

    public static func render(_ copy: CrewHandout) throws -> Data {
        try Task.checkCancellation()
        guard copy.shareable, copy.tasks > 0 else { throw InventoryCopyError.empty }
        let es = copy.spanish
        let intro = try [copy.scope, copy.instruction].flatMap { try LetterPaper.wrap($0, width: 513, size: 11) }
        let address = try copy.destination.map { try LetterPaper.wrap($0, width: 513, size: 12.5, bold: true) } ?? []
        let footer = try LetterPaper.wrap(copy.note, width: 512, size: 10.5)
        guard footer.count <= 3 else { throw InventoryCopyError.layout }

        let bodyTop: CGFloat = 127 + CGFloat(intro.count) * 16 + CGFloat(address.count) * 19
        let nextTop: CGFloat = 89
        var top = bodyTop
        var pages = [[Block]]()
        var current = [Block]()
        for section in copy.sections {
            for (index, row) in section.rows.enumerated() {
                try Task.checkCancellation()
                let job = try Block(row: row)
                var header = index == 0 ? try Block(heading: section.heading) : nil
                if top + job.height + (header?.height ?? 0) > 696 {
                    guard !current.isEmpty else { throw InventoryCopyError.layout }
                    pages.append(current)
                    current = []
                    top = nextTop
                    if header == nil {
                        header = try Block(heading: section.heading + (es ? " · sigue" : " · continued"))
                    }
                }
                if let header {
                    current.append(header)
                    top += header.height
                }
                guard top + job.height <= 696 else { throw InventoryCopyError.layout }
                current.append(job)
                top += job.height
            }
        }
        if !current.isEmpty { pages.append(current) }
        return try LetterPaper.document(pages) { paper, page, number in
            let count = es ? "Página \(number) de \(pages.count)" : "Page \(number) of \(pages.count)"
            paper.label("HOMER", 48, 47, 11, bold: true, green: true)
            paper.label(count, 564, 47, 11, bold: true, green: true, right: true)
            if number == 1 {
                paper.label(copy.title, 48, 79, 26, title: true, green: true)
                paper.label(copy.summary, 48, 103, 14, bold: true)
                var y: CGFloat = 126
                for line in intro {
                    paper.line(line, 48, y)
                    y += 16
                }
                for line in address {
                    paper.line(line, 48, y + 1)
                    y += 19
                }
            } else {
                paper.label(copy.title, 48, 73, 17, title: true, green: true)
                paper.label(copy.summary, 564, 73, 11, bold: true, right: true)
            }
            var cursor = number == 1 ? bodyTop : nextTop
            for block in page {
                try Task.checkCancellation()
                block.paint(paper, top: cursor)
                cursor += block.height
            }
            paper.rule(706, strong: true)
            for (i, line) in footer.enumerated() {
                paper.line(line, 48, 724 + CGFloat(i) * 14)
            }
        }
    }
}
