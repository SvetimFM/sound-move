import CoreVideo

/// A coarse detail signal, independent of object recognition. Compare
/// luminance along both axes at three scales. Averaging each direction
/// separately keeps the scale of the previous horizontal measurement.
public enum WalkthroughImageDetail {
    /// nil means the buffer could not be inspected. Never substitute a
    /// passing score. Both supported formats have an 8-bit first plane.
    public static func measure(_ pixelBuffer: CVPixelBuffer) -> Double? {
        let format = CVPixelBufferGetPixelFormatType(pixelBuffer)
        guard format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
            || format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            CVPixelBufferGetPlaneCount(pixelBuffer) == 2,
            CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let luma = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0) else { return nil }
        let width = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
        let stride = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)
        guard let length = size(width, height, stride) else { return nil }
        return score(UnsafeRawBufferPointer(start: luma, count: length),
                     width: width, height: height, bytesPerRow: stride)
    }

    private static func size(_ width: Int, _ height: Int, _ stride: Int) -> Int? {
        guard (8...16_384).contains(width), (8...16_384).contains(height),
              (width...65_536).contains(stride) else { return nil }
        return (height - 1) * stride + width
    }

    static func score(_ bytes: UnsafeRawBufferPointer, width: Int, height: Int, bytesPerRow: Int) -> Double? {
        guard let need = size(width, height, bytesPerRow), bytes.count >= need else { return nil }
        var h1 = 0, h2 = 0, h4 = 0
        var v1 = 0, v2 = 0, v4 = 0
        var samples = 0
        // Each neighbor must still be inside the active pixels. The
        // stride can include arbitrary padding or extended pixels.
        for y in stride(from: 0, to: height - 4, by: 4) {
            let row = y * bytesPerRow
            for x in stride(from: 0, to: width - 4, by: 4) {
                let i = row + x
                let p = Int(bytes[i])
                let a = p - Int(bytes[i + 1])
                let b = p - Int(bytes[i + 2])
                let c = p - Int(bytes[i + 4])
                let d = p - Int(bytes[i + bytesPerRow])
                let e = p - Int(bytes[i + 2 * bytesPerRow])
                let f = p - Int(bytes[i + 4 * bytesPerRow])
                h1 += a * a
                h2 += b * b
                h4 += c * c
                v1 += d * d
                v2 += e * e
                v4 += f * f
                samples += 1
            }
        }
        guard samples > 0 else { return nil }
        return Double(max(h1, h2, h4, v1, v2, v4)) / (Double(samples) * 255 * 255)
    }
}

/// A failed comparison cannot establish that a scene held still. This
/// small timer lives with the serial analysis queue for one session.
public struct WalkthroughHold: Sendable {
    private var start: ContinuousClock.Instant?
    public init() {}

    public mutating func reset() { start = nil }

    public mutating func measure(at now: ContinuousClock.Instant) -> Double {
        guard let start, start <= now else {
            self.start = now
            return 0
        }
        let elapsed = (now - start).components
        return Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
    }
}
