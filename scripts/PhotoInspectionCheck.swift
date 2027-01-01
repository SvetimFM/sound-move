import Foundation

/// Synthetic holdout for the private photo inspection aid. Different
/// pattern families from the unit tests, no customer photos or labels.
/// A correct location is the tile containing the entire introduced patch.
/// A local visual change can equally well be a reflection or a shadow.
@main
enum PhotoInspectionCheck {
    static func main() throws {
        let side = InspectionSamples.side
        var marked = 0, pointed = 0, missed = 0, wrong = 0
        var clean = 0, falseHints = 0, unrelated = 0, unrelatedHints = 0

        for scene in 0..<54 {
            let dx = scene % 5 - 2, dy = (scene / 5) % 5 - 2
            let brightness = scene * 19 % 31 - 15
            let tile = InspectionArea(rawValue: scene % 9)!
            let left = tile.rawValue % 3 * 36 + 8 + scene % 10
            let top = tile.rawValue / 3 * 36 + 8 + (scene * 7) % 11
            let mark = scene.isMultiple(of: 2) ? 24 : 233
            let amplitude = [45, 74, 51, 33, 49, 56][scene/9]

            func sceneTone(_ col: Int, _ row: Int, _ seed: Int) -> Int {
                let a = col + 40 + seed, b = row + 40 - seed
                let horizontal = 0.42 * Double(a) + sin(0.32 * Double(b))
                let joint = cos(0.39 * Double(b + a)) + sin(horizontal)
                let grain = ((a * 17 + b * 11 + a * b * 43) % 17) - 8
                let band = (a / 11 + 3 * (b / 13)) % 5 == 0 ? 20 : 0
                return 116 + Int(joint * Double(amplitude) / 2) + grain + band
            }
            func pixels(_ fn: (Int, Int) -> Int) -> InspectionSamples {
                var bytes = [UInt8]()
                for y in 0..<side {
                    for x in 0..<side { bytes.append(UInt8(clamping: fn(x,y))) }
                }
                return InspectionSamples(width: 720, height: 960, luma: bytes)!
            }
            let base = pixels { sceneTone($0,$1,scene) }
            func shifted(_ x: Int, _ y: Int) -> Int {
                let noise = (3 * y + 13 * x + scene) % 11 - 5
                return sceneTone(x - dx, y - dy, scene) + brightness + noise
            }
            let plain = pixels(shifted)
            let patch = pixels { x,y in
                (left..<left + 8).contains(x) && (top..<top + 6).contains(y) ? mark : shifted(x,y)
            }
            let different = pixels { x,y in sceneTone(y,side-1-x,scene+7) }
            func hints(_ second: InspectionSamples) -> [InspectionArea] {
                let answer = PhotoInspection.compare(base, second, sameViewConfirmed: true)
                if case .inspect(let areas) = answer { return areas }
                return []
            }
            clean += 1
            unrelated += 1
            marked += 1
            if !hints(plain).isEmpty { falseHints += 1 }
            if !hints(different).isEmpty { unrelatedHints += 1 }
            let selected = hints(patch)
            if selected.isEmpty { missed += 1 }
            else if selected == [tile] { pointed += 1 }
            else { wrong += 1 }
        }
        print("Inserted 8 by 6 patches, \(marked) pairs, \(pointed) correct thirds, \(missed) abstentions, \(wrong) wrong or extra areas")
        print("Shift, brightness and noise only, \(clean) pairs, \(falseHints) hints")
        print("Different rotated texture, \(unrelated) pairs, \(unrelatedHints) hints")
        // A regression threshold on this particular synthetic sample.
        // These cases say nothing about the true positive rate for damage.
        guard pointed >= 36 && wrong == 0 && falseHints == 0 && unrelatedHints == 0 else { exit(1) }
    }
}
