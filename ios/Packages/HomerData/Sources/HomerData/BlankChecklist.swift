import CoreGraphics
import CoreText
import Foundation
import HomerDomain

/// Shared page geometry for public checklists. The export entry points
/// take a language only. No file, household, answer or date is needed.
struct BlankChecklist {
    enum Block {
        case heading(String)
        case note(String)
        case list([String])
    }

    let title: String
    let blocks: [Block]
    let writing: String?

    private struct Line {
        let text: CTLine
        let x: CGFloat
        let y: CGFloat
        let box: Bool
    }

    private struct Layout {
        var lines: [Line] = []
        var headings: [(String, CGFloat)] = []
        var cursor: CGFloat = 116

        init(page: BlankChecklist, size: CGFloat) throws {
            let step = size * 1.32
            for block in page.blocks {
                switch block {
                case .heading(let label):
                    headings.append((label, cursor))
                    cursor += 30
                case .note(let value):
                    for text in try LetterPaper.wrap(value, width: 512, size: size) {
                        lines.append(.init(text: text, x: 48, y: cursor, box: false))
                        cursor += step
                    }
                    cursor += 10
                case .list(let labels):
                    for label in labels {
                        let parts = try LetterPaper.wrap(label, width: 483, size: size)
                        for (index, text) in parts.enumerated() {
                            lines.append(.init(text: text, x: 75, y: cursor, box: index == 0))
                            cursor += step
                        }
                        cursor += 11
                    }
                    cursor += 13
                }
            }
        }
    }

    private func fit() throws -> Layout {
        let limit: CGFloat = writing == nil ? 752 : 653
        for size: CGFloat in [12.5, 12, 11.5, 11] {
            if let layout = try? Layout(page: self, size: size), layout.cursor <= limit { return layout }
        }
        throw InventoryCopyError.layout
    }

    static func render(_ pages: [BlankChecklist], pageLabel: String) throws -> Data {
        try LetterPaper.document(pages) { paper, sheet, page in
            let layout = try sheet.fit()
            paper.label("Sound Move", 48, 54, 15, bold: true, green: true)
            paper.label("\(pageLabel)  \(page) / \(pages.count)", 564, 54, 11, bold: true, green: true, right: true)
            paper.rule(65, strong: true)
            paper.label(sheet.title, 48, 94, 24, title: true, green: true)
            for (label, at) in layout.headings {
                paper.label(label, 48, at, 17, bold: true, green: true)
            }
            paper.cg.setLineWidth(1)
            paper.cg.setStrokeColor(CGColor(red: 0.09, green: 0.26, blue: 0.20, alpha: 1))
            for line in layout.lines {
                if line.box {
                    paper.cg.stroke(CGRect(x: 49, y: 792 - line.y - 2, width: 14, height: 14))
                }
                paper.line(line.text, line.x, line.y)
            }
            if let writing = sheet.writing {
                // Leave at least 12 points after the text, then give any
                // free space to pen-and-paper follow-up.
                let count = min(6, max(2, Int((722 - layout.cursor) / 34)))
                let start = 734 - CGFloat(count) * 34
                paper.label(writing, 48, start, 12, bold: true, green: true)
                for index in 1...count { paper.rule(start + 34 * CGFloat(index)) }
            }
        }
    }
}
