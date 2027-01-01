import CoreGraphics
import CoreText
import Foundation
import HomerDomain

/// A US letter page with measured text blocks. Close the PDF before
/// returning any data so an interruption cannot publish a partial copy.
struct LetterPaper {
    let cg: CGContext

    static func document<T>(
        _ pages: [T], checkSize: (Int) throws -> Void = { _ in }, paint: (LetterPaper, T, Int) throws -> Void
    ) throws -> Data {
        guard !pages.isEmpty else { throw InventoryCopyError.empty }
        let bytes = NSMutableData()
        var rect = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let destination = CGDataConsumer(data: bytes),
            let cg = CGContext(consumer: destination, mediaBox: &rect, nil)
        else { throw InventoryCopyError.layout }
        var open = true
        defer { if open { cg.closePDF() } }
        for (index, page) in pages.enumerated() {
            try Task.checkCancellation()
            do {
                cg.beginPDFPage(nil)
                defer { cg.endPDFPage() }
                try paint(LetterPaper(cg: cg), page, index + 1)
            }
            try Task.checkCancellation()
            try checkSize(bytes.length)
        }
        // Finalize the cross-reference table before copying the buffer.
        cg.closePDF()
        open = false
        try Task.checkCancellation()
        try checkSize(bytes.length)
        guard bytes.length > 0 else { throw InventoryCopyError.layout }
        return bytes as Data
    }

    static func string(
        _ label: String, size: CGFloat, bold: Bool = false, title: Bool = false,
        green: Bool = false
    ) -> NSAttributedString {
        let family = title ? "Georgia" : bold ? "Helvetica-Bold" : "Helvetica"
        let ink = CGColor(red: 0.10, green: 0.15, blue: 0.14, alpha: 1)
        let forest = CGColor(red: 0.08, green: 0.26, blue: 0.21, alpha: 1)
        return NSAttributedString(
            string: label,
            attributes: [
                .font: CTFontCreateWithName(family as CFString, size, nil),
                .foregroundColor: green ? forest : ink,
            ])
    }

    static func wrap(_ label: String, width: CGFloat, size: CGFloat, bold: Bool = false) throws -> [CTLine] {
        let text = string(label, size: size, bold: bold)
        let typesetter = CTTypesetterCreateWithAttributedString(text)
        var first = 0
        var result = [CTLine]()
        while first < text.length {
            var count = CTTypesetterSuggestLineBreak(typesetter, first, Double(width))
            if count == 0 { count = CTTypesetterSuggestClusterBreak(typesetter, first, Double(width)) }
            guard count > 0, count <= text.length - first else { throw InventoryCopyError.layout }
            let line = CTTypesetterCreateLine(typesetter, .init(location: first, length: count))
            var top: CGFloat = 0
            var bottom: CGFloat = 0
            let w = CTLineGetTypographicBounds(line, &top, &bottom, nil)
            guard w - CTLineGetTrailingWhitespaceWidth(line) <= width + 1,
                top + bottom <= (bold ? 18 : 15)
            else { throw InventoryCopyError.layout }
            first += count
            result.append(line)
        }
        guard !result.isEmpty else { throw InventoryCopyError.layout }
        return result
    }

    func line(_ text: CTLine, _ x: CGFloat, _ y: CGFloat) {
        cg.textMatrix = .identity
        cg.textPosition = .init(x: x, y: 792 - y)
        CTLineDraw(text, cg)
    }

    func label(
        _ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat,
        bold: Bool = false, title: Bool = false, green: Bool = false, right: Bool = false
    ) {
        let s = Self.string(text, size: size, bold: bold, title: title, green: green)
        let content = CTLineCreateWithAttributedString(s)
        let width = CTLineGetTypographicBounds(content, nil, nil, nil)
        line(content, right ? x - width : x, y)
    }

    func rule(_ y: CGFloat, strong: Bool = false) {
        let color =
            strong
            ? CGColor(red: 0.08, green: 0.26, blue: 0.21, alpha: 1)
            : CGColor(red: 0.67, green: 0.74, blue: 0.71, alpha: 1)
        cg.setStrokeColor(color)
        cg.setLineWidth(strong ? 1.1 : 0.6)
        cg.move(to: .init(x: 48, y: 792 - y))
        cg.addLine(to: .init(x: 564, y: 792 - y))
        cg.strokePath()
    }
}
