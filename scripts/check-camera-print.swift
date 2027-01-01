// Run alongside check-camera-modules.swift using the verified seven-page
// fixture only. The normal run supplies observations. --apple additionally
// exercises the real readers on the same in-memory images and fails closed.
import CoreGraphics
import Foundation
import HomerDomain
@testable import HomerData

@MainActor enum CameraPrintChecks {
    private enum Issue: Error { case fixture, frame, pixels, result }
    private static let scale = 2
    private static let width = 528

    /// Render only the marked rectangle at 144 dpi. Core Graphics uses a
    /// bottom-left origin. The handout source measures from the top edge.
    private static func picture(_ document: CGPDFDocument, page number: Int) throws -> CGImage {
        let top = number < 4 ? 150 : 154
        let height = number < 4 ? 500 : 337
        guard let page = document.page(at: number), page.rotationAngle == 0,
              page.getBoxRect(.mediaBox) == CGRect(x: 0, y: 0, width: 612, height: 792),
              let context = CGContext(data: nil, width: width * scale, height: height * scale, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw Issue.frame }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        context.translateBy(x: -42, y: CGFloat(top + height - 792))
        context.drawPDFPage(page)
        guard let image = context.makeImage() else { throw Issue.frame }
        return image
    }

    // Inspect the actual rendered pixels and crops. No characters are
    // inferred here. Checking an empty band prevents a solid page passing.
    private static func ink(_ image: CGImage) throws -> Int {
        var pixels = Array(repeating: UInt8(255), count: image.width * image.height)
        try pixels.withUnsafeMutableBytes { buffer in
            guard let canvas = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                                         bitsPerComponent: 8, bytesPerRow: image.width,
                                         space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { throw Issue.pixels }
            canvas.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return pixels.reduce(0) { $0 + ($1 < 165 ? 1 : 0) }
    }

    private static func ink(_ image: CGImage, _ x: Int, _ y: Int, _ w: Int, _ h: Int) throws -> Int {
        let rect = CGRect(x: x * scale, y: y * scale, width: w * scale, height: h * scale)
        guard let region = image.cropping(to: rect), region.width == w * scale, region.height == h * scale
        else { throw Issue.frame }
        return try ink(region)
    }

    private static func source(_ document: CGPDFDocument, _ number: Int) async throws -> PrintedPage {
        let image = try picture(document, page: number)
        let page = try await DocumentCameraBatch(count: 1) { _ in
            DocumentCameraPicture(image, orientation: .up)
        }.inventory()
        let height = number < 4 ? 500 : 337
        guard page.image.width == width * scale, page.image.height == height * scale else { throw Issue.frame }
        for left in [0, width - 20] {
            for top in [0, height - 20] {
                guard try ink(page.image, left, top, 20, 20) > 35 else { throw Issue.frame }
            }
        }
        return page
    }

    private static func checkList(_ page: PrintedPage, _ sheet: PracticeReading.Sheet) async throws {
        let words = sheet == .english
            ? ["2 Chairs", "4 Lamps", "Mirror", "2 Chairs", "Door code 0000", "3 Plates"]
            : ["2 Sillas", "4 Lámparas", "Espejo", "2 Sillas", "Código 0000", "3 Platos"]
        var observations: [PrintedPage.Detection] = []
        for (index, word) in words.enumerated() {
            let baseline = 75 + index * 75
            guard try ink(page.image, 42, baseline - 38, 462, 48) > 900,
                  try ink(page.image, 42, baseline + 14, 462, 8) == 0 else { throw Issue.pixels }
            let frame = CGRect(x: 42.0 / 528, y: 1 - CGFloat(baseline + 10) / 500,
                               width: 462.0 / 528, height: 48.0 / 500)
            observations.append(.init(reading: .init(word, confidence: 1), bounds: frame))
        }
        let checked = try await page.read { [observations] _ in observations }
        let output = PracticeReading(sheet: sheet, list: checked.list, visible: Set(checked.strips.keys))
        guard output.expectedOrder, output.matches.count == 5, output.matches.allSatisfy(\.matches),
              output.unrecognized == 0, output.omitted == 1, checked.strips[4] == nil, checked.positions[4] == nil,
              checked.list.checked.isEmpty, checked.list.entries.isEmpty else { throw Issue.result }
        for line in checked.list.rows {
            guard let crop = checked.strips[line.id], try ink(crop) > 900,
                  let window = checked.positions[line.id], let wide = page.strip(window), try ink(wide) > 900
            else { throw Issue.pixels }
        }
        print("Rendered list · \(sheet.rawValue) · six ink bands separated, five item crops and five full-width views checked")
    }

    private static func checkOffer(_ page: PrintedPage, _ sheet: PracticeReading.Sheet) async throws {
        let names = sheet == .english ? ["Dining chairs", "Boxes"] : ["Sillas de comedor", "Cajas"]
        let counts = ["4", "18"]
        var observations: [PrintedPage.Detection] = []
        for (index, name) in names.enumerated() {
            let baseline = 127 + index * 49
            let y = 1 - CGFloat(baseline + 4) / 337
            for (x, w) in [(22, 63), (104, 218), (443, 66)] {
                guard try ink(page.image, x, baseline - 22, w, 26) > 85 else { throw Issue.pixels }
            }
            // Deliberately attach the row number to the label and put
            // the real quantity in a second, non-selectable observation.
            observations.append(.init(reading: .init("\(77 + index) \(name)", confidence: 1),
                                      bounds: CGRect(x: 22.0 / 528, y: y, width: 312.0 / 528, height: 26.0 / 337)))
            observations.append(.init(reading: .init(counts[index], confidence: 1),
                                      bounds: CGRect(x: 443.0 / 528, y: y, width: 66.0 / 528, height: 26.0 / 337)))
        }
        let checked = try await page.read { [observations] _ in observations }
        var list = checked.list
        guard list.rows.map(\.label) == names, list.rows.map(\.id) == [0, 2], list.omitted == 2,
              list.rows.allSatisfy({ $0.concern == .columns && $0.suggestedCount == nil })
        else { throw Issue.result }
        for (index, line) in list.rows.enumerated() {
            guard let location = checked.positions[line.id], let wide = page.strip(location),
                  wide.width == width * scale, let crop = checked.strips[line.id], crop.width < wide.width
            else { throw Issue.result }
            let mid = wide.height / (2 * scale)
            guard try ink(wide, 22, mid - 14, 63, 28) > 85, try ink(wide, 443, mid - 14, 66, 28) > 85
            else { throw Issue.pixels }
            try list.check(line.id, label: line.label, count: counts[index], on: list.page)
        }
        guard try list.offerLines() == "4 × \(names[0])\n18 × \(names[1])", list.pieces == 22 else { throw Issue.result }
        print("Rendered offer · \(sheet.rawValue) · both columns visible, 77 and 78 withheld, 22 manually checked pieces")
    }

    /// A control can pass while this fails. Exercise both languages even
    /// after the first failure. Never echo a transcript or a QR payload.
    private static func appleList(_ page: PrintedPage, _ sheet: PracticeReading.Sheet) async -> Bool {
        let name = "Apple Vision list · \(sheet.rawValue)"
        do {
            let result = try await CameraExercises.inventory(page, sheet: sheet)
            let matches = result.matches.filter(\.matches).count
            print("\(name) · \(matches) of 5 lines, order \(result.expectedOrder), \(result.omitted) omitted, \(result.unrecognized) extra")
            return matches == 5 && result.expectedOrder && result.omitted == 1 && result.unrecognized == 0
        } catch let issue as PrintedListIssue {
            print("\(name) · \(issue)")
        } catch {
            print("\(name) · incomplete")
        }
        return false
    }

    private static func appleExamples() async -> Bool {
        do {
            let samples = try await ScannerExamples.run()
            let paper: Bool
            switch samples.paper {
            case .read(let rows):
                print("Apple Vision sample · \(rows.exact.count) of 3 lines, \(rows.uncertain.count) uncertain, \(rows.extra) extra")
                paper = rows.complete
            default:
                print("Apple Vision sample · \(samples.paper)")
                paper = false
            }
            print("Generated label · \(samples.label)")
            print("JPEG · \(samples.jpeg)")
            print("HEIC · \(samples.heic)")
            return paper && samples.label == .matched && samples.jpeg == .opened && samples.heic == .opened
        } catch {
            print("Generated examples · incomplete")
            return false
        }
    }

    static func run(file: URL, apple: Bool) async throws -> Bool {
        guard file.lastPathComponent == "Homer - practice scans.pdf",
              let document = CGPDFDocument(file as CFURL), !document.isEncrypted, document.numberOfPages == 7
        else { throw Issue.fixture }
        var inputs: [(PrintedPage, PracticeReading.Sheet)] = []
        for (index, sheet) in [PracticeReading.Sheet.english, .spanish].enumerated() {
            let list = try await source(document, 2 + index)
            try await checkList(list, sheet)
            try await checkOffer(source(document, 6 + index), sheet)
            inputs.append((list, sheet))
        }
        print("Print controls passed with supplied readings. No recognition result inferred.")
        guard apple else { return true }
        var passed = true
        for (page, sheet) in inputs {
            if !(await appleList(page, sheet)) { passed = false }
        }
        if !(await appleExamples()) { passed = false }
        return passed
    }
}
