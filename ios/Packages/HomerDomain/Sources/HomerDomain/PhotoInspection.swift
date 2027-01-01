import Foundation

/// A small, transient luminance plane. The display and household record
/// continue to use the originals. Never persist or export this plane.
public struct InspectionSamples: Sendable {
    public static let side = 108
    let width: Int
    let height: Int
    let luma: [UInt8]

    public init?(width: Int, height: Int, luma: [UInt8]) {
        guard (1...65_536).contains(width), (1...65_536).contains(height),
            luma.count == Self.side * Self.side
        else { return nil }
        self.width = width
        self.height = height
        self.luma = luma
    }
}

public enum InspectionHint: Equatable, Sendable {
    case needsConfirmation, sameSamples, differentShapes, tooLittleDetail, poorMatch, noClearArea
    case inspect([InspectionArea])

    public var title: String {
        switch self {
        case .needsConfirmation: "Check the pictures first"
        case .sameSamples: "These views look alike at this size"
        case .differentShapes: "Different framing"
        case .tooLittleDetail: "Too little detail to compare"
        case .poorMatch: "Couldn’t line up these views"
        case .noClearArea: "No single area stood out"
        case .inspect: "Take a closer look"
        }
    }
    public var detail: String {
        switch self {
        case .needsConfirmation: "Only use this for the same side of the same piece, photographed from a similar angle."
        case .sameSamples: "Check that you chose two different photos. Fine marks or color changes can still be missed."
        case .differentShapes: "Try a similar distance and orientation, or check the pictures manually."
        case .tooLittleDetail: "A wider, sharper or better lit picture may help. You can still check manually."
        case .poorMatch: "Check by hand. Lighting, motion, different backgrounds and repeated patterns can interfere."
        case .noClearArea:
            "Check the entire piece yourself. This check can miss fine marks, edges, color changes and damage."
        case .inspect:
            "These areas look different in a small grayscale copy. A reflection, shadow or change in angle can do this. Check in person before describing anything."
        }
    }
}

/// Local aid for finding an area to look at, never an assessment of
/// damage. Tests cover changes of known location and explicit abstentions.
/// No part of this value belongs in a condition record or claim.
public enum PhotoInspection {
    private static let n = InspectionSamples.side
    private static let search = 4

    private struct Tone {
        let mean: Double
        let contrast: Double
        let edges: Int

        init(_ pixels: [UInt8]) {
            var total = 0
            var squares = 0
            var edges = 0
            for i in pixels.indices {
                let p = Int(pixels[i])
                total += p
                squares += p * p
                if i >= n && i % n != 0,
                    abs(p - Int(pixels[i - 1])) + abs(p - Int(pixels[i - n])) >= 24
                {
                    edges += 1
                }
            }
            let average = Double(total) / Double(pixels.count)
            mean = average
            contrast = sqrt(max(0, Double(squares) / Double(pixels.count) - average * average))
            self.edges = edges
        }

        func usable() -> Bool {
            contrast >= 12 && edges >= n * n / 24 && (24...231).contains(mean)
        }
    }

    private struct Shift {
        let x: Int
        let y: Int
        let cost: Int
        var offset: Int { y * n + x }
    }

    public static func compare(
        _ first: InspectionSamples, _ second: InspectionSamples, sameViewConfirmed: Bool
    ) -> InspectionHint {
        guard sameViewConfirmed else { return .needsConfirmation }
        guard min(first.width, first.height, second.width, second.height) >= 2 * n else { return .tooLittleDetail }
        let a = Double(first.width) / Double(first.height)
        let b = Double(second.width) / Double(second.height)
        guard max(a, b) / min(a, b) <= 1.04, min(a, b) >= 0.4, max(a, b) <= 2.5 else { return .differentShapes }
        guard first.luma != second.luma else { return .sameSamples }
        let initial = Tone(first.luma)
        let later = Tone(second.luma)
        guard initial.usable(), later.usable() else { return .tooLittleDetail }
        let gain = initial.contrast / later.contrast
        guard (0.75...1.33).contains(gain), abs(initial.mean - later.mean) <= 40 else { return .poorMatch }
        let original = first.luma.map { Int($0) }
        let adjusted = second.luma.map { pixel in
            Int(((Double(pixel) - later.mean) * gain + initial.mean).rounded())
        }
        guard let shift = registration(original, adjusted) else { return .poorMatch }
        return locate(original, adjusted, shift)
    }

    /// Estimate one small translation only. Compare identical interior
    /// samples for all candidates, limiting the influence of a new mark.
    /// A boundary minimum, expensive fit or competing solution is ambiguous.
    private static func registration(_ a: [Int], _ b: [Int]) -> Shift? {
        var shifts: [Shift] = []
        let interior = stride(from: search, to: n - search, by: 2)
        let count = ((n - 2 * search) / 2) * ((n - 2 * search) / 2)
        for y in -search...search {
            for x in -search...search {
                let offset = y * n + x
                var cost = 0
                for row in interior {
                    let start = row * n
                    for col in interior {
                        let i = start + col
                        cost += min(32, abs(a[i] - b[i + offset]))
                    }
                }
                shifts.append(Shift(x: x, y: y, cost: cost))
            }
        }
        guard let best = shifts.min(by: { $0.cost < $1.cost }),
            abs(best.x) < search, abs(best.y) < search, best.cost < count * 9
        else { return nil }
        for other in shifts where abs(other.x - best.x) > 1 || abs(other.y - best.y) > 1 {
            if other.cost - best.cost < count * 2 { return nil }
        }
        return best
    }

    /// Count a strong residual only when one pixel falls outside its
    /// counterpart's immediate neighborhood. Ignore isolated specks.
    /// Results describe the delivery image, in upright coordinates.
    private static func locate(_ a: [Int], _ b: [Int], _ shift: Shift) -> InspectionHint {
        func outside(_ tone: Int, _ array: [Int], _ i: Int) -> Bool {
            let high = max(array[i], array[i - 1], array[i + 1], array[i - n], array[i + n])
            let low = min(array[i], array[i - 1], array[i + 1], array[i - n], array[i + n])
            return tone > high + 16 || tone < low - 16
        }
        var hits = [Bool](repeating: false, count: n * n)
        for y in 1..<(n - 1) {
            guard (1..<(n - 1)).contains(y + shift.y) else { continue }
            for x in 1..<(n - 1) {
                guard (1..<(n - 1)).contains(x + shift.x) else { continue }
                let i = y * n + x
                let j = i + shift.offset
                if abs(a[i] - b[j]) >= 32, outside(b[j], a, i) || outside(a[i], b, j) { hits[j] = true }
            }
        }
        var counts = [Int](repeating: 0, count: 9)
        for i in hits.indices where hits[i] {
            guard hits[i - 1] || hits[i + 1] || hits[i - n] || hits[i + n] else { continue }
            let row = (i / n) / (n / 3)
            let col = (i % n) / (n / 3)
            counts[row * 3 + col] += 1
        }
        guard counts.reduce(0, +) <= n * n / 18 else { return .poorMatch }
        let candidates = InspectionArea.allCases.filter { counts[$0.rawValue] >= 16 }.sorted {
            counts[$0.rawValue] > counts[$1.rawValue]
        }
        if candidates.isEmpty { return .noClearArea }
        return candidates.count <= 2 ? .inspect(candidates) : .poorMatch
    }
}
