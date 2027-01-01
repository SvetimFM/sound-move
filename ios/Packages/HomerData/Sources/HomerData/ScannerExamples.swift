import CoreGraphics
import CoreText
import Foundation
import HomerDomain
import ImageIO
import Synchronization
import UniformTypeIdentifiers
import Vision

/// Optional, local checks. No file URL, camera, store, account, permission
/// request or network client. Every input is made in memory for this run.
public enum ScannerExamples {
    typealias BarcodeReader = @Sendable (CGImage) async throws -> [String?]

    @concurrent public static func run() async throws -> ScannerCheck {
        try await check(pageReader: PrintedPage.vision, labelReader: barcodes)
    }

    @concurrent static func check(
        pageReader: @escaping PrintedPage.Reader, labelReader: @escaping BarcodeReader,
        timeout: Duration = .seconds(10)
    ) async throws -> ScannerCheck {
        try Task.checkCancellation()
        let text = try await readPage(pageReader, timeout: timeout)
        try Task.checkCancellation()
        let label = try await readLabel(labelReader, timeout: timeout)
        try Task.checkCancellation()
        let target = pattern()
        let jpeg = autoreleasepool { roundTrip(target, type: .jpeg) }
        try Task.checkCancellation()
        let heic = autoreleasepool { roundTrip(target, type: .heic) }
        try Task.checkCancellation()
        return ScannerCheck(paper: text, label: label, jpeg: jpeg, heic: heic)
    }

    private static func readPage(_ reader: @escaping PrintedPage.Reader,
                                 timeout: Duration) async throws -> ScannerCheck.TextResult {
        do {
            guard let example = page() else { return .noImage }
            let picture = try await PrintedPage.prepare(example)
            let result = try await picture.read(timeout: timeout, using: reader)
            return .read(.init(result.list, visible: Set(result.strips.keys)))
        } catch is CancellationError { throw CancellationError() }
        catch let issue as PrintedListIssue { return .init(issue: issue) }
        catch { return .unavailable }
    }

    private static func canvas(_ width: Int, _ height: Int) -> CGContext? {
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Two visibly different pages for the isolated UI rehearsal only.
    @MainActor public static func practicePaperwork() -> DocumentCameraBatch {
        DocumentCameraBatch(count: 2) { number in
            guard let context = canvas(850, 1100) else { throw DocumentCameraIssue.missing }
            let lines = number == 0
                ? ["Practice pickup", "1 of 2", "Two boxes", "No payment"]
                : ["Practice delivery", "2 of 2", "Two boxes", "No signature"]
            for (i, text) in lines.enumerated() {
                let font = CTFontCreateWithName("Helvetica-Bold" as CFString, i == 0 ? 68 : 44, nil)
                let line = NSAttributedString(string: text, attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1),
                ])
                context.textPosition = CGPoint(x: 60, y: 950 - i * 175)
                CTLineDraw(CTLineCreateWithAttributedString(line), context)
            }
            guard let image = context.makeImage() else { throw DocumentCameraIssue.missing }
            return DocumentCameraPicture(image, orientation: .up)
        }
    }
    #endif

    static func page() -> Data? {
        guard let context = canvas(1350, 800) else { return nil }
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 76, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1),
        ]
        for (index, example) in ScannerCheck.Line.allCases.enumerated() {
            let line = NSAttributedString(string: example.text, attributes: attributes)
            context.textPosition = CGPoint(x: 70, y: 610 - index * 170)
            CTLineDraw(CTLineCreateWithAttributedString(line), context)
        }
        guard let image = context.makeImage() else { return nil }
        return encode(image, type: .png)
    }

    /// Exercise the real sticker renderer with an isolated, short-lived
    /// ID. Decode a rasterized copy of the printed page, not an input string.
    static func label(_ id: UUID) throws -> CGImage {
        let owner = UUID(), home = UUID(), room = UUID()
        let board = MoveBoard(
            move: .init(id: UUID(), householdId: owner, originHomeId: home,
                        destinationHomeId: UUID(), dateWindow: nil, captureIntent: nil),
            rooms: [.init(id: room, householdId: owner, homeId: home, name: "Room", kind: .other)],
            boxes: [.init(id: id, householdId: owner, homeId: home, roomId: room,
                          number: 1, contentsSummary: nil, fragile: false, captureIds: [], itemIds: [])])
        guard let example = BoxLabelContent.reviewed(on: board, id: id) else { throw InventoryCopyError.layout }
        let pdf = try BoxLabelPDF.render(example)
        guard let provider = CGDataProvider(data: pdf as CFData),
              let document = CGPDFDocument(provider), document.numberOfPages == 1,
              let page = document.page(at: 1), let context = canvas(576, 864)
        else { throw InventoryCopyError.layout }
        context.scaleBy(x: 2, y: 2)
        context.drawPDFPage(page)
        guard let picture = context.makeImage() else { throw InventoryCopyError.layout }
        return picture
    }

    private static let readingLabel = Mutex(false)
    private static func readLabel(_ reader: @escaping BarcodeReader,
                                  timeout: Duration) async throws -> ScannerCheck.QR {
        let id = UUID()
        guard let example = try? label(id) else { return .noImage }
        try Task.checkCancellation()
        guard readingLabel.withLock({ busy in
            guard !busy else { return false }
            busy = true
            return true
        }) else { return .busy }
        do {
            let result = try await DocumentTextExtractor.withTimeout(timeout) {
                defer { readingLabel.withLock { $0 = false } }
                return try await reader(example)
            }
            return .compare(result, with: id)
        } catch is CancellationError { throw CancellationError() }
        catch is DocumentTextExtractor.OCRTimeoutError { return .timeout }
        catch { return .unavailable }
    }

    private static func barcodes(_ image: CGImage) async throws -> [String?] {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Result { try autoreleasepool {
                    let request = VNDetectBarcodesRequest()
                    request.symbologies = [.qr]
                    try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
                    return (request.results ?? []).map(\.payloadStringValue)
                }}
                continuation.resume(with: result)
            }
        }
    }

    /// The black half and the white half must both survive. A container,
    /// plausible dimensions or an encoder success alone never count.
    static func pattern() -> CGImage? {
        guard let context = canvas(640, 480) else { return nil }
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 320, height: 480))
        return context.makeImage()
    }

    private static func encode(_ image: CGImage, type: UTType) -> Data? {
        let bytes = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(bytes, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest), bytes.length > 0 else { return nil }
        return bytes as Data
    }

    static func roundTrip(_ target: CGImage?, type: UTType) -> ScannerCheck.Picture {
        guard let target else { return .noImage }
        guard let data = encode(target, type: type) else { return .encoding }
        return inspect(data, type: type)
    }

    static func inspect(_ data: Data, type: UTType) -> ScannerCheck.Picture {
        guard let file = try? InspectionPhoto.checkedSource(data),
              CGImageSourceGetType(file) as String? == type.identifier,
              let result = try? InspectionPhoto(data), result.image.width == 640, result.image.height == 480
        else { return .decoding }
        var samples = [UInt8](repeating: 128, count: 256)
        return samples.withUnsafeMutableBytes { bytes -> ScannerCheck.Picture in
            guard let context = CGContext(data: bytes.baseAddress, width: 16, height: 16,
                bitsPerComponent: 8, bytesPerRow: 16, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return .decoding }
            context.interpolationQuality = .high
            context.draw(result.image, in: CGRect(x: 0, y: 0, width: 16, height: 16))
            for row in 2...13 {
                guard bytes[row * 16 + 3] < 50, bytes[row * 16 + 12] > 205 else { return .decoding }
            }
            return .opened
        }
    }
}
