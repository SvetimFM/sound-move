// Run the same extracted modules as Camera Check without a camera,
// SwiftUI host, signing identity, third-party service, or stored move.
import CoreGraphics
import Foundation
import HomerContracts
import HomerDomain
@testable import HomerData

@main @MainActor struct CameraModuleChecks {
    private enum Issue: Error { case failed(String, Int) }

    static func need(_ value: Bool, _ message: String, _ line: Int = #line) throws {
        if !value { throw Issue.failed(message, line) }
    }

    static func main() async {
        let args = CommandLine.arguments
        guard args.count == 2 || (args.count == 3 && args[2] == "--apple") else { exit(2) }
        let strict = args.count == 3
        do {
            try await controls()
            let complete = try await CameraPrintChecks.run(file: URL(fileURLWithPath: args[1]), apple: strict)
            guard complete else {
                print("Mac reader checks incomplete. Record the failures above. No camera or live device result.")
                exit(1)
            }
            if strict { print("Mac reader examples matched. A physical device still needs its own trial.") }
            else { print("Supplied observations only. Use --apple to exercise the Mac readers.") }
        } catch {
            print("Camera Check control failed · \(error)")
            exit(1)
        }
    }

    private static func controls() async throws {
        try tickets()
        try markers()
        try counts()
        try await lists()
        try await documents()
        print("Camera Check · trial lifecycle, QR allowlist, local frame counts, practice lists, PDF order and cancellation passed.")
        print("These controls have no live camera or real text recognition.")
    }

    private static func tickets() throws {
        var trial = CameraTrial<Int>()
        trial.begin(active: false)
        try need(trial.ticket == nil, "Inactive trial opened")
        var seen = Set<UUID>()
        for i in 1...250 {
            trial.begin(active: true)
            guard let a = trial.camera else { throw Issue.failed("Missing first attempt", #line) }
            try need(seen.insert(a.id).inserted, "Reused attempt")
            trial.begin(active: true)
            trial.receive(-1, for: a)
            try need(trial.camera == a, "Received unprepared input")
            if i.isMultiple(of: 2) { try need(trial.prepare(a), "Could not prepare") }
            trial.clear()
            trial.begin(active: true)
            guard let b = trial.camera else { throw Issue.failed("Missing fresh attempt", #line) }
            try need(seen.insert(b.id).inserted, "Reused a stopped attempt")
            trial.fail("Old", for: a)
            try need(!trial.prepare(a) && trial.camera == b, "Old camera gained access")
            try need(trial.prepare(b) && !trial.prepare(b) && trial.camera == nil, "Duplicate finish")
            trial.begin(active: true)
            trial.receive(-1, for: a)
            trial.fail("Late", for: a)
            try need(trial.ticket == b, "Received previous answer")
            if i.isMultiple(of: 3) {
                trial.fail("Expected", for: b)
                trial.receive(-1, for: b)
                guard case .failed("Expected") = trial.state else { throw Issue.failed("Lost failure", #line) }
            } else {
                trial.receive(i, for: b)
                trial.fail("Extra", for: b)
                trial.receive(-1, for: b)
                guard case .result(let value) = trial.state, value == i else { throw Issue.failed("Result overwritten", #line) }
            }
            trial.clear()
            trial.receive(-1, for: b)
            guard case .idle = trial.state else { throw Issue.failed("Received after cancellation", #line) }
        }
    }

    private static func markers() throws {
        let a = "homer:box:8c751a30-10aa-4b12-88fe-0000000000a1"
        let b = "homer:box:8c751a30-10aa-4b12-88fe-0000000000b2"
        try liveTagLogic(a, b)
        try need(CheckMarker.allCases.count == 2 && CheckMarker.read(a) == .a && CheckMarker.read(b) == .b,
                 "Wrong practice code")
        try need(CheckMarker.a.label == "Tag A" && CheckMarker.b.label == "Tag B", "Wrong visible letter")
        for invalid in [a.uppercased(), b + "\n", a + " ", " " + a, a + "\0", "https://example.invalid", "",
                        "homer:box:" + CheckMarker.a.rawValue.uppercased(), CheckMarker.b.rawValue,
                        BoxQRCode.encode(boxId: UUID()), a + b, String(repeating: "x", count: 20_000)] {
            try need(CheckMarker.read(invalid) == nil, "Accepted unrelated input")
        }
        for i in a.indices {
            var changed = a
            changed.replaceSubrange(i...i, with: "z")
            try need(CheckMarker.read(changed) == nil, "Accepted corrupted input")
        }
    }

    private static func liveTagLogic(_ a: String, _ b: String) throws {
        let wrong = "https://example.invalid/private"
        let values = [a, b, wrong]
        for method in [PracticeTags.Method.collect, .tap] {
            for i in 0..<81 {
                var check = PracticeTags()
                check.method = method
                check.flow.start()
                let token = check.flow.attempt
                check.read(a, from: check.input, attempt: token)
                try need(!check.hasReading, "Read before permission")
                check.flow.permission(nil, for: token, active: true)
                for other in [LabelScanFlow.Input.tapQR, .batch, .sticker] where other != check.input {
                    check.read(a, from: other, attempt: token)
                    try need(!check.hasReading && check.flow.accepts(token), "Switched tag method")
                }
                var seen = Set<CheckMarker>()
                var unknown = false
                var repeatSeen = false
                var active = true
                var order = i
                for _ in 0..<4 {
                    let index = order % 3
                    order /= 3
                    if active {
                        if index == 2 { unknown = true }
                        else if !seen.insert(index == 0 ? .a : .b).inserted { repeatSeen = true }
                        if seen.count == 2 || method == .tap { active = false }
                    }
                    check.read(values[index], from: check.input, attempt: token)
                    try need(check.markers == seen && check.unrelated == unknown, "Incorrect practice identity")
                    try need(check.repeated == repeatSeen && check.flow.accepts(token) == active, "Incorrect pause or repeat")
                    let text = [seen.contains(.a) ? "Tag A" : nil, seen.contains(.b) ? "Tag B" : nil]
                        .compactMap { $0 }.joined(separator: " and ")
                    try need(check.labels == text, "Wrong visible letters or unrecognized value")
                }
                check.flow.pause()
                check.flow.start()
                let next = check.flow.attempt
                try need(!check.hasReading && !check.repeated && next != token, "Stale reading after retry")
                check.flow.permission(nil, for: next, active: true)
                check.read(b, from: check.input, attempt: token)
                try need(!check.hasReading, "Stale tag after retry")
                check.read(b, from: check.input, attempt: next)
                try need(check.markers == [.b], "Lost first fresh tag")
                check.method = method == .tap ? .collect : .tap
                check.read(b, from: check.input, attempt: next)
                try need(!check.hasReading && check.flow.phase == .paused, "Changed method inherited a tag")
                check.clear()
                try need(check.labels.isEmpty, "Uncleared tag")
            }
        }
        var interrupted = PracticeTags()
        interrupted.method = .collect
        interrupted.flow.start()
        let token = interrupted.flow.attempt
        interrupted.flow.permission(nil, for: token, active: true)
        interrupted.read(a, from: .batch, attempt: token)
        interrupted.flow.resigned()
        interrupted.read(b, from: .batch, attempt: token)
        try need(interrupted.labels == "Tag A", "Read a second tag behind an inactive scene")
        interrupted.clear()
        interrupted.read(b, from: .batch, attempt: token)
        try need(!interrupted.hasReading, "Tag returned after clear")
        print("Both methods matched 162 four-input sequences, changes, pauses, retries and stale results.")
    }

    private static func counts() throws {
        let frame = WalkthroughSample(jpegData: Data([1]), steady: false)
        let hold = WalkthroughSample(jpegData: Data([2]), steady: true)
        for reason in [LocalCounter.Phase.stopped, .interrupted, .unavailable, .denied] {
            let counter = LocalCounter()
            try need(counter.count == 0 && counter.sampling, "Started with stale count")
            try need(!counter.offer(WalkthroughSample(jpegData: Data())), "Counted empty image")
            try need(!counter.offer(WalkthroughSample(jpegData: Data(count: 12 * 1024 * 1024 + 1))), "Too large")
            try need(counter.offer(frame) && counter.offer(hold) && counter.offer(hold), "Dropped selected frame")
            switch reason {
            case .stopped: counter.stop()
            case .interrupted: counter.pause()
            default: counter.cameraUnavailable(denied: reason == .denied)
            }
            counter.pause()
            counter.stop()
            counter.cameraUnavailable(denied: true)
            try need(!counter.sampling && counter.phase == reason && !counter.offer(frame), "Reopened retired intake")
            try need(counter.count == 3 && counter.change == 1 && counter.steady == 2, "Wrong frame counts")
        }
    }

    private static func lists() async throws {
        let page = try await DocumentCameraBatch(count: 1) { _ in
            DocumentCameraPicture(try Self.paper(dark: true), orientation: .up)
        }.inventory()
        for sheet in PracticeReading.Sheet.allCases {
            let rows = sheet == .english
                ? ["2 Chairs", "4 Lamps", "Mirror", "2 Chairs", "Door code 0000", "3 Plates"]
                : ["2 Sillas", "4 Lámparas", "Espejo", "2 Sillas", "Código 0000", "3 Platos"]
            let checked = try await page.read { _ in
                rows.enumerated().map { i, text in
                    .init(reading: .init(text, confidence: 1),
                          bounds: .init(x: 0.1, y: 0.85 - CGFloat(i) * 0.15, width: 0.8, height: 0.12))
                }
            }
            let result = PracticeReading(sheet: sheet, list: checked.list, visible: Set(checked.strips.keys))
            try need(result.matches.count == 5 && result.expectedOrder && result.matches.allSatisfy(\.matches),
                     "Missed a reading or crop")
            try need(result.omitted == 1 && result.unrecognized == 0 && result.matches[2].observed == nil,
                     "Wrong omission or invented mirror count")
            try need(result.matches.map(\.sourceLine) == [1, 2, 3, 4, 6], "Collapsed a duplicate")
            for missing in 0..<5 {
                var visible = Set(checked.strips.keys)
                visible.remove(checked.list.rows[missing].id)
                let subset = PracticeReading(sheet: sheet, list: checked.list, visible: visible)
                try need(subset.matches.filter(\.matches).count == 4 && !subset.matches[missing].hasCrop, "Lost crop")
            }
            let hidden = "Private Sofa"
            let values = [rows[1], rows[0], rows[2], rows[4], rows[5].replacingOccurrences(of: "3", with: "8"), hidden]
            let bad = try PrintedList(values.enumerated().map { i, text in
                .init(text, confidence: i == 2 ? 0.25 : 1)
            })
            let incorrect = PracticeReading(sheet: sheet, list: bad, visible: Set(bad.rows.map(\.id)))
            try need(incorrect.unrecognized == 1 && incorrect.omitted == 1 && !incorrect.expectedOrder,
                     "Didn’t distinguish unknown, private and reordered rows")
            try need(!incorrect.matches[2].matches && incorrect.matches[2].uncertain && !incorrect.matches[3].present,
                     "Uncertain mirror or missing chair went unnoticed")
            try need(!incorrect.matches[4].matches && incorrect.matches[4].observed == 8, "Missed count change")
            let description = String(reflecting: incorrect)
            try need(!description.contains(hidden) && !description.contains("0000"), "Kept unrelated words")
        }
    }

    private static func paper(dark: Bool) throws -> CGImage {
        guard let cg = CGContext(data: nil, width: 320, height: 440, bitsPerComponent: 8, bytesPerRow: 0,
                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw Issue.failed("Missing canvas", #line) }
        cg.setFillColor(CGColor(gray: dark ? 0.04 : 0.87, alpha: 1))
        cg.fill(.init(x: 0, y: 0, width: 320, height: 440))
        guard let value = cg.makeImage() else { throw Issue.failed("Missing image", #line) }
        return value
    }

    private static func center(_ image: CGImage) throws -> UInt8 {
        try need(image.width == 1224 && image.height == 1584, "Wrong PDF preview size")
        guard let sample = image.cropping(to: .init(x: 600, y: 780, width: 16, height: 16)),
              let cg = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1,
                                 space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let bytes = cg.data else { throw Issue.failed("Sampling failed", #line) }
        cg.draw(sample, in: .init(x: 0, y: 0, width: 1, height: 1))
        return bytes.load(as: UInt8.self)
    }

    private static func documents() async throws {
        let pair = DocumentCameraBatch(count: 2) { index in
            DocumentCameraPicture(try Self.paper(dark: index == 0), orientation: .up)
        }
        let pages = try await pair.paperwork(remaining: 2)
        for reverse in [false, true] {
            let result = try await CameraExercises.paperwork(reverse ? Array(pages.reversed()) : pages)
            let first = try center(result.first)
            let second = try center(result.second)
            try need(reverse ? first > 190 && second < 60 : first < 60 && second > 190, "Reversed, blank or copied page")
        }
        for invalid in [[], [pages[0]], pages + [pages[1]]] {
            do {
                _ = try await CameraExercises.paperwork(invalid)
                throw Issue.failed("Accepted other than two pages", #line)
            } catch PaperScan.Failure.unreadable {}
        }
        do {
            _ = try await pair.inventory()
            throw Issue.failed("Multiple pages passed as one list", #line)
        } catch DocumentCameraIssue.onePage {}
        let stopped = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await CameraExercises.paperwork(pages)
        }
        do {
            _ = try await stopped.value
            throw Issue.failed("Completed after cancelling", #line)
        } catch is CancellationError {}
    }
}
