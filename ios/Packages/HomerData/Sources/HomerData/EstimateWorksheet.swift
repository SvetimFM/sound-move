import CoreGraphics
import CoreText
import Foundation
import HomerDomain

/// Two sides of one US letter sheet. Only the reviewed message and a blank
/// response form reach the PDF context. Never pass the whole move, raw
/// clipboard, phone numbers or a previous company's terms to the renderer.
public enum EstimateWorksheet {
    @concurrent public static func prepare(_ request: EstimateRequest) async throws -> Data {
        try Task.checkCancellation()
        return try render(request)
    }

    public static func render(_ request: EstimateRequest) throws -> Data {
        let bytes = NSMutableData()
        var bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let sink = CGDataConsumer(data: bytes),
              let cg = CGContext(consumer: sink, mediaBox: &bounds, nil) else { throw MoveInputError.invalid }
        let page = Sheet(cg: cg)
        cg.beginPDFPage(nil)
        page.header("Request for an estimate", page: 1)
        try page.message(request.text)
        page.footer("Please attach your written terms and supporting details.", page: 1)
        cg.endPDFPage()
        cg.beginPDFPage(nil)
        page.header("Response notes", page: 2)
        page.draw("Use one copy for each reply. Keep the original estimate with these notes.", 48, 145, 12)
        let prompts = request.replyPrompts
        let height = 522 / CGFloat(prompts.count)
        for (index, label) in prompts.enumerated() {
            let top = 167 + height * CGFloat(index)
            page.draw(label, 48, top + 16, 11, bold: true)
            page.rule(48, top + height - 4, 516)
        }
        page.footer("For comparison only. This sheet does not accept any terms.", page: 2)
        cg.endPDFPage()
        cg.closePDF()
        guard bytes.length > 0 else { throw MoveInputError.invalid }
        return bytes as Data
    }

    private struct Sheet {
        let cg: CGContext
        let forest = CGColor(red: 0.08, green: 0.26, blue: 0.21, alpha: 1)
        let ink = CGColor(red: 0.10, green: 0.15, blue: 0.14, alpha: 1)
        let line = CGColor(red: 0.54, green: 0.60, blue: 0.57, alpha: 1)
        func draw(_ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, bold: Bool = false,
                  serif: Bool = false, accent: Bool = false) {
            let name = serif ? "Georgia" : (bold ? "Helvetica-Bold" : "Helvetica")
            let value = NSAttributedString(string: text, attributes: [
                .font: CTFontCreateWithName(name as CFString, size, nil), .foregroundColor: accent ? forest : ink
            ])
            cg.textMatrix = .identity
            cg.textPosition = .init(x: x, y: 792 - y)
            CTLineDraw(CTLineCreateWithAttributedString(value), cg)
        }

        func rule(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, accent: Bool = false) {
            cg.setStrokeColor(accent ? forest : line)
            cg.setLineWidth(accent ? 1.15 : 0.65)
            cg.move(to: CGPoint(x: x, y: 792 - y))
            cg.addLine(to: CGPoint(x: x + width, y: 792 - y))
            cg.strokePath()
        }

        func header(_ text: String, page: Int) {
            draw("HOMER   /   SEATTLE", 48, 52, 10, bold: true, accent: true)
            draw(page == 1 ? "01    REQUEST" : "02    RESPONSE", 470, 52, 10, bold: true, accent: true)
            rule(48, 65, 516, accent: true)
            draw(text, 48, 113, 32, serif: true, accent: true)
        }

        func footer(_ text: String, page: Int) {
            rule(48, 712, 516, accent: true)
            draw(text, 48, 735, 11)
            draw("\(page) / 2", 539, 735, 11, bold: true, accent: true)
        }

        func message(_ text: String) throws {
            // Use paragraph breaks from the message itself. Long place names
            // and every selected option must fit. Never silently truncate.
            for size: CGFloat in [14, 13, 12, 11] {
                var height = size * 1.37
                let paragraph = withUnsafePointer(to: &height) { lineHeight in
                    var setting = CTParagraphStyleSetting(spec: .minimumLineHeight,
                        valueSize: MemoryLayout<CGFloat>.size, value: lineHeight)
                    return CTParagraphStyleCreate(&setting, 1)
                }
                let value = NSAttributedString(string: text, attributes: [
                    .font: CTFontCreateWithName("Helvetica" as CFString, size, nil),
                    .foregroundColor: ink, NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph
                ])
                let frame = CTFramesetterCreateWithAttributedString(value)
                let path = CGPath(rect: CGRect(x: 48, y: 100, width: 516, height: 550), transform: nil)
                let body = CTFramesetterCreateFrame(frame, CFRange(location: 0, length: value.length), path, nil)
                guard CTFrameGetVisibleStringRange(body).length == value.length else { continue }
                cg.textMatrix = .identity
                CTFrameDraw(body, cg)
                return
            }
            throw MoveInputError.invalid
        }
    }
}
