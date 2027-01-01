import CoreGraphics
import CoreImage.CIFilterBuiltins
import CoreText
import Foundation
import HomerDomain

/// One 4 × 6 inch paper sticker. Keep the same quiet space around the
/// QR whether the fragile line is present or not. Fail the whole export
/// if the machine-readable reference could not be rendered.
public enum BoxLabelPDF {
    public static let pageSize = CGSize(width: 288, height: 432)

    @concurrent public static func prepare(_ label: BoxLabelContent) async throws -> Data {
        try render(label)
    }

    public static func render(_ label: BoxLabelContent) throws -> Data {
        try Task.checkCancellation()
        let bytes = NSMutableData()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(label.qrPayload.utf8)
        filter.correctionLevel = "M"
        guard let matrix = filter.outputImage else { throw InventoryCopyError.layout }
        // Read the generator's native bitmap. Rendering a transformed CI
        // image can depend on an available GPU even for monochrome output.
        // Ink the actual square modules as vectors, sharp at any print density.
        guard let bitmap = matrix.cgImage ?? CIContext().createCGImage(matrix, from: matrix.extent),
            (23...45).contains(bitmap.width), bitmap.width == bitmap.height
        else { throw InventoryCopyError.layout }
        let width = bitmap.width
        let stride = 204 / width
        let side = stride * width
        let pattern = try gray(bitmap)
        var page = CGRect(origin: .zero, size: pageSize)
        guard stride >= 4, side >= 154,
            let sink = CGDataConsumer(data: bytes),
            let cg = CGContext(consumer: sink, mediaBox: &page, nil)
        else { throw InventoryCopyError.layout }
        try Task.checkCancellation()
        let number = try centered(label.numberLabel, size: 38, bold: true)
        let room = try centered(label.roomName, size: 20, bold: false)
        let warning = try centered(label.spanish ? "FRÁGIL" : "FRAGILE", size: 20, bold: true)
        cg.beginPDFPage(nil)
        cg.setFillColor(CGColor(gray: 1, alpha: 1))
        cg.fill(page)
        cg.textMatrix = .identity
        for (record, y) in [(number, 364), (room, 324), (warning, 288)] {
            if y == 288 && !label.fragile { continue }
            cg.textPosition = CGPoint(x: record.1, y: CGFloat(y))
            CTLineDraw(record.0, cg)
        }
        cg.setFillColor(CGColor(gray: 0, alpha: 1))
        cg.setShouldAntialias(false)
        let left = (pageSize.width - CGFloat(side)) / 2
        for y in 0..<width {
            var x = 0
            while x < width {
                if pattern[y * width + x] >= 128 {
                    x += 1
                    continue
                }
                let start = x
                while x < width && pattern[y * width + x] < 128 { x += 1 }
                let box = CGRect(
                    x: left + CGFloat(start * stride), y: CGFloat(36 + side - (y + 1) * stride),
                    width: CGFloat((x - start) * stride), height: CGFloat(stride))
                cg.addRect(box)
            }
        }
        cg.fillPath()
        cg.endPDFPage()
        cg.closePDF()
        try Task.checkCancellation()
        guard bytes.length > 0 else { throw InventoryCopyError.layout }
        return bytes as Data
    }

    private static func gray(_ bitmap: CGImage) throws -> [UInt8] {
        let n = bitmap.width
        var pattern = [UInt8](repeating: 255, count: n * n)
        try pattern.withUnsafeMutableBytes { bytes in
            guard
                let ctx = CGContext(
                    data: bytes.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { throw InventoryCopyError.layout }
            ctx.interpolationQuality = .none
            ctx.draw(bitmap, in: CGRect(x: 0, y: 0, width: n, height: n))
        }
        let ink = pattern.count { $0 < 128 }
        guard ink > 100, ink < n * n - 100 else { throw InventoryCopyError.layout }
        return pattern
    }

    private static func centered(_ title: String, size: CGFloat, bold: Bool) throws -> (CTLine, CGFloat) {
        for font in stride(from: size, through: 14, by: -1) {
            let text = LetterPaper.string(title, size: font, bold: bold)
            let line = CTLineCreateWithAttributedString(text)
            let width = CTLineGetTypographicBounds(line, nil, nil, nil)
            if width <= 242 { return (line, (pageSize.width - width) / 2) }
        }
        throw InventoryCopyError.layout
    }
}
