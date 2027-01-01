import CoreGraphics
import Foundation
import HomerDomain
import Synchronization
import Vision

/// One temporary page. There is deliberately no store, network client,
/// photo identifier, path or original file in this value.
public struct PrintedPage: Sendable, Identifiable {
    public let id = UUID()
    public let image: CGImage
    private init(_ image: CGImage) { self.image = image }

    @concurrent static func fromScanner(_ picture: DocumentCameraPicture) async throws -> Self {
        try Task.checkCancellation()
        let image = try autoreleasepool { try picture.upright() }
        try Task.checkCancellation()
        return Self(image)
    }

    @concurrent func clockwise() async throws -> Self {
        try await Self.fromScanner(DocumentCameraPicture(image, orientation: .right))
    }

    public func strip(_ window: PrintedList.Window) -> CGImage? {
        guard let row = window.pixels(width: image.width, height: image.height) else { return nil }
        return image.cropping(to: CGRect(x: 0, y: row.lowerBound, width: image.width, height: row.count))
    }

    @concurrent public static func prepare(_ data: Data) async throws -> Self {
        try Task.checkCancellation()
        let image: CGImage
        do { image = try await PhotoDesk.shared.run { try InspectionPhoto.printedInventory(data) } }
        catch PhotoReviewError.tooLarge { throw PrintedListIssue.size }
        catch is CancellationError { throw CancellationError() }
        catch { throw PrintedListIssue.image }
        return Self(image)
    }

    /// Vision supplies a normalized rectangle with the origin at the lower
    /// left. An absent or invalid box must never show some other row.
    struct Detection: Sendable {
        let reading: PrintedList.Reading
        let bounds: CGRect

        var band: ClosedRange<Double>? {
            let values = [bounds.origin.x, bounds.origin.y, bounds.size.width, bounds.size.height]
            guard values.allSatisfy({ $0.isFinite && (0...1).contains($0) }),
                bounds.width > 0, bounds.height > 0, bounds.maxX <= 1.00001, bounds.maxY <= 1.00001
            else { return nil }
            return Double(bounds.minY)...Double(bounds.maxY)
        }

        func crop(in image: CGImage) -> CGImage? {
            guard band != nil else { return nil }
            let width = CGFloat(image.width)
            let height = CGFloat(image.height)
            let page = CGRect(x: 0, y: 0, width: width, height: height)
            let rect = CGRect(
                x: bounds.minX * width, y: (1 - bounds.maxY) * height,
                width: bounds.width * width, height: bounds.height * height)
                .insetBy(dx: -2, dy: -2).integral.intersection(page)
            guard !rect.isEmpty else { return nil }
            return image.cropping(to: rect)
        }
    }

    struct Checked: Sendable {
        let list: PrintedList
        let strips: [Int: CGImage]
        let positions: [Int: PrintedList.Window]
    }
    typealias Reader = @Sendable (CGImage) async throws -> [Detection]

    @concurrent func read(timeout: Duration = .seconds(20), using reader: @escaping Reader = vision) async throws -> Checked {
        try Task.checkCancellation()
        let lines: [Detection]
        do {
            lines = try await DocumentTextExtractor.withTimeout(timeout) { try await reader(image) }
        } catch is DocumentTextExtractor.OCRTimeoutError { throw PrintedListIssue.timeout }
        catch let issue as PrintedListIssue { throw issue }
        catch is CancellationError { throw CancellationError() }
        catch { throw PrintedListIssue.unavailable }
        try Task.checkCancellation()
        var list = try PrintedList(lines.map(\.reading))
        var strips: [Int: CGImage] = [:]
        for row in list.rows { strips[row.id] = lines[row.id].crop(in: image) }
        var bands: [Int: ClosedRange<Double>] = [:]
        for (index, line) in lines.enumerated() { bands[index] = line.band }
        var positions: [Int: PrintedList.Window] = [:]
        for id in strips.keys {
            guard let band = bands[id] else { continue }
            positions[id] = .near(min(1, (band.lowerBound + band.upperBound) / 2),
                                  width: image.width, height: image.height)
        }
        try list.checkImage(bands: bands, visible: Set(strips.keys))
        try Task.checkCancellation()
        return Checked(list: list, strips: strips, positions: positions)
    }

    /// A timed-out synchronous Vision request may still be unwinding.
    /// Bound the number of images retained by such a request to one.
    private static let recognizing = Mutex(false)
    static func vision(_ image: CGImage) async throws -> [Detection] {
        try Task.checkCancellation()
        guard recognizing.withLock({ busy in
            guard !busy else { return false }
            busy = true
            return true
        }) else { throw PrintedListIssue.busy }
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Result { try autoreleasepool { try recognize(image) } }
                recognizing.withLock { $0 = false }
                continuation.resume(with: result)
            }
        }
    }

    private static func recognize(_ image: CGImage) throws -> [Detection] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Do not autocorrect product names or counts. Let the person
        // check each reading against the printed row instead.
        request.usesLanguageCorrection = false
        let available = try request.supportedRecognitionLanguages()
        let languages = ["en-US", "es-ES"].filter(available.contains)
        guard !languages.isEmpty else { throw PrintedListIssue.unavailable }
        request.recognitionLanguages = languages
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let results = request.results ?? []
        guard results.count <= PrintedList.limit else { throw PrintedListIssue.limit }
        return results.map { line in
            let entry = line.topCandidates(1).first
            return Detection(
                reading: .init(entry?.string ?? "", confidence: entry?.confidence ?? 0), bounds: line.boundingBox)
        }
    }
}
