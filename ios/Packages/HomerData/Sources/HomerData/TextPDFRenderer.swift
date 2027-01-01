import CoreGraphics
import CoreText
import Foundation

/// Lays plain text out as a US-letter PDF, paginating automatically - what the crew briefing's
/// "or a PDF" share option uses (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2 "Crew
/// briefing card": "Shared as text or a PDF through the share sheet"). CoreGraphics/CoreText
/// only, no UIKit - the same choice `DebugLaunchSupport.renderPDF` already makes for the demo
/// quote PDFs, which is what keeps this testable here rather than needing to live, untested, in
/// the app target (CLAUDE.md "No logic in the app target"). `CrewBriefing.text` decides the
/// words; this only draws them.
public enum TextPDFRenderer {
    /// US letter at 72 dpi, matching `DebugLaunchSupport.renderPDF`'s own page size.
    public static let defaultPageSize = CGSize(width: 612, height: 792)

    public static func render(title: String, bodyText: String, pageSize: CGSize = defaultPageSize, margin: CGFloat = 40) -> Data {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data) else { return Data() }
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return Data() }

        let fullText = title.isEmpty ? bodyText : "\(title)\n\n\(bodyText)"
        let attributed = NSAttributedString(string: fullText, attributes: [.font: CTFontCreateWithName("Helvetica" as CFString, 12, nil)])
        let framesetter = CTFramesetterCreateWithAttributedString(attributed)
        let textRect = mediaBox.insetBy(dx: margin, dy: margin)
        let path = CGPath(rect: textRect, transform: nil)
        let totalLength = attributed.length

        var consumedSoFar = 0
        repeat {
            context.beginPDFPage(nil)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: consumedSoFar, length: 0), path, nil)
            CTFrameDraw(frame, context)
            context.endPDFPage()
            let visibleRange = CTFrameGetVisibleStringRange(frame)
            // A frame that makes no forward progress (an empty/zero-size text rect) would loop
            // forever otherwise - always finishes after exactly one page in that case.
            guard visibleRange.length > 0 else { break }
            consumedSoFar = visibleRange.location + visibleRange.length
        } while consumedSoFar < totalLength
        context.closePDF()
        return data as Data
    }
}
