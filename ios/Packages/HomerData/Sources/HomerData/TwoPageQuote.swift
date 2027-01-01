#if DEBUG
import CoreGraphics
import CoreText
import Foundation
import HomerContracts
import HomerDomain
import PDFKit

/// Fake-gateway rehearsal only. The selectable text on the second
/// page is long enough to look like an ordinary text PDF. An image on
/// the same page changes the price, without adding words to that layer.
public enum TwoPageQuote {
    public static let company = "Juniper Example Transfer"
    public static let total = "Total: $4,850.00"
    public static let changed = "Grand total: $5,850.00"
    // Keep the text layer neutral. A version heading alone can now
    // require review, even before the second-page picture is read.
    public static let note = "Details of your household move"
    public static let pages = [
        [company, "Household moving services", total, "Review all pages before making a choice."].joined(
            separator: "\n"),
        note,
    ]
    /// The reading has no extracted dates. Two offline devices record
    /// different answers from the selectable line and the printed change.
    public static let datePage = pages[0] + "\nPickup: 2028-02-29\nDelivery: 2028-03-04"
    public static let dateChange = "Pickup: 2028-03-01"
    public static func datePDF() throws -> Data {
        try pdf(heading: "Change to pickup", first: datePage, imageLine: dateChange)
    }
    public static var proposal: QuoteExtraction {
        .init(
            vendor: .init(
                name: .init(value: company, span: .init(page: 1, quote: company)),
                usdot: nil, mcNumber: nil, role: .init(value: .unknown, span: nil)),
            quoteType: .init(value: .unknown, span: nil),
            total: .init(value: .init(amountCents: 485000, currency: "USD"), span: .init(page: 1, quote: total)),
            lineItems: [], includedServices: [], excludedServices: [], inventory: [],
            basis: .init(value: .unknown, span: nil),
            estimatedWeightLb: nil, estimatedVolumeCuFt: nil, valuation: .init(value: .unknown, span: nil),
            pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil)
    }

    private static func draw(_ line: String, size: CGFloat, in context: CGContext, at origin: CGPoint) {
        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let ink = CGColor(gray: 0, alpha: 1)
        let body = NSAttributedString(string: line, attributes: [.font: font, .foregroundColor: ink])
        context.textPosition = origin
        CTLineDraw(CTLineCreateWithAttributedString(body), context)
    }

    /// Omit the image only for a test that compares actual rendered pixels.
    public static func pdf(
        includeRevision: Bool = true, heading: String = note, first: String = pages[0],
        imageLine: String = changed
    ) throws -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
            let context = CGContext(consumer: consumer, mediaBox: &box, nil)
        else { throw MoveInputError.invalid }
        context.beginPDFPage(nil)
        for (n, row) in first.split(separator: "\n").enumerated() {
            draw(String(row), size: n == 2 ? 26 : 18, in: context, at: CGPoint(x: 48, y: 722 - CGFloat(n) * 52))
        }
        context.endPDFPage()
        context.beginPDFPage(nil)
        draw(heading, size: 20, in: context, at: CGPoint(x: 48, y: 722))
        if includeRevision {
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                let bitmap = CGContext(
                    data: nil, width: 1032, height: 208, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { throw MoveInputError.invalid }
            bitmap.setFillColor(CGColor(gray: 1, alpha: 1))
            bitmap.fill(CGRect(x: 0, y: 0, width: 1032, height: 208))
            draw(imageLine, size: 66, in: bitmap, at: CGPoint(x: 4, y: 76))
            guard let image = bitmap.makeImage() else { throw MoveInputError.invalid }
            context.draw(image, in: CGRect(x: 48, y: 576, width: 516, height: 104))
        }
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }
}
#endif
