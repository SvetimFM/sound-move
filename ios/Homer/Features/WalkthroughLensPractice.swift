#if DEBUG
import HomerData
import HomerDomain
import SwiftUI
import UIKit

extension WalkthroughLens {
    /// Runs only with a synthetic stepper. Allow screenshot and rehearsal
    /// entry points to reach the same states without touching the camera.
    static func practiceStepper() -> FakeWalkthroughStepper {
        var script = FakeWalkthroughStepper.defaultScript
        #if HOMER_REHEARSAL
        if ProcessInfo.processInfo.arguments.contains("--homer-practice-answer") {
            let keep = script[1].actions.filter {
                if case .askUser = $0 { return false }
                return true
            }
            script[1] = .init(
                actions: keep + [
                    .askUser(.init(id: "practice", question: "How many shelves are full?", options: [], aboutRef: nil))
                ])
        }
        #endif
        return FakeWalkthroughStepper(script: script, delay: .milliseconds(80))
    }

    static func play(_ count: Int, on run: WalkthroughRun) async {
        for step in 0..<count {
            guard !Task.isCancelled, run.sampling else { return }
            if let card = run.session.activeGuidance { run.respond(to: card, outcome: .done) }
            if let q = run.session.activeQuestion { try? run.reply(to: q, answer: q.options.first) }
            guard run.offer(.init(jpegData: practicePhoto(step))) else { return }
            await run.waitForCurrentWork()
        }
    }
    static func practicePhoto(_ step: Int) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: 800, height: 600)
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.86) { context in
            func fill(_ color: UIColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat = 0) {
                color.setFill()
                UIBezierPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius).fill()
            }
            let blue = UIColor(red: 0.11, green: 0.28, blue: 0.45, alpha: 1)
            let cushion = UIColor(red: 0.19, green: 0.39, blue: 0.59, alpha: 1)
            let wood = UIColor(red: 0.77, green: 0.56, blue: 0.36, alpha: 1)
            let tape = UIColor(red: 0.94, green: 0.81, blue: 0.61, alpha: 1)
            fill(.init(white: 0.92, alpha: 1), 0, 0, 800, 600)
            fill(.init(white: 0.80, alpha: 1), 0, 410, 800, 190)
            fill(wood, 40, 30, 240, 290)
            for x in [CGFloat(50), 165] {
                fill(tape, x, 40, 105, 270)
                fill(.brown, x + 48, 163, 11, 11, 5)
            }
            // The guide highlights the bookcase at (0.05, 0.05, 0.3, 0.5).
            fill(.init(red: 0.42, green: 0.27, blue: 0.19, alpha: 1), 51, 41, 217, 264)
            for row in 0..<3 {
                let base: CGFloat = 118 + CGFloat(row) * 86
                for column in 0..<10 {
                    let h: CGFloat = 44 + CGFloat((row * 19 + column * 13) % 29)
                    fill(
                        [blue, cushion, tape, .systemTeal, .systemOrange][(column + row) % 5],
                        56 + CGFloat(column) * 20.4, base - h, 18, h, 2)
                }
                fill(wood, 51, base, 218, 8)
            }
            fill(wood, 636, 38, 134, 202)
            fill(tape, 644, 46, 55, 184)
            fill(tape, 706, 46, 55, 184)
            fill(.brown, 685, 136, 9, 9, 4)
            fill(.brown, 711, 136, 9, 9, 4)
            fill(.white, 345, 54, 205, 154)
            fill(.init(red: 0.65, green: 0.78, blue: 0.84, alpha: 1), 354, 63, 187, 136)
            fill(blue, 82, 240, 442, 195, 24)
            for i in 0..<3 { fill(cushion, 100 + 136 * CGFloat(i), 255, 128, 105, 15) }
            fill(blue, 84, 374, 169, 103, 10)
            fill(cushion, 96, 368, 145, 71, 9)
            fill(blue, 493, 315, 36, 118, 10)
            for i in 0..<(step < 2 ? 6 : 8) {
                let x: CGFloat = 548 + 72 * CGFloat(i % 3)
                let y: CGFloat = 430 - 64 * CGFloat(i / 3)
                fill(wood, x, y, 68, 60, 2)
                fill(tape, x + 27, y, 14, 22)
                fill(.white, x + 9, y + 36, 38, 12)
            }
            let caption = "Practice room  ·  \(step+1)"
            caption.draw(
                at: CGPoint(x: 30, y: 532),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 25, weight: .medium), .foregroundColor: UIColor.black,
                ])
        }
    }
}
#endif
