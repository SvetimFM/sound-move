import CoreGraphics
import Foundation
import HomerDomain

/// Only compiled into Camera Check. Use the same production readers
/// without adding a household, storage client or network client.
public enum CameraExercises {
    public static func inventory(_ page: PrintedPage, sheet: PracticeReading.Sheet) async throws -> PracticeReading {
        let checked = try await page.read()
        try Task.checkCancellation()
        return PracticeReading(sheet: sheet, list: checked.list, visible: Set(checked.strips.keys))
    }

    public struct Pair: Sendable {
        public let first: CGImage
        public let second: CGImage
    }

    @concurrent public static func paperwork(_ pages: [PaperScan.Page]) async throws -> Pair {
        guard pages.count == 2 else { throw PaperScan.Failure.unreadable }
        var copy = PaperScan()
        try copy.appendBatch(pages)
        let data = try await copy.pdf()
        try Task.checkCancellation()
        guard try PaperScan.pageCount(data) == 2 else { throw PaperScan.Failure.unreadable }
        let first = try await PaperScan.preview(data, number: 1, total: 2)
        let second = try await PaperScan.preview(data, number: 2, total: 2)
        try Task.checkCancellation()
        return Pair(first: first, second: second)
    }
}
