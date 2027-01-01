// Exercise the Mac test host without importing Homer or reading a household.
// Only generated data. The package and device tests run independently.
// Run with swift scripts/check-mac-services.swift
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Security
import UniformTypeIdentifiers
import Vision

struct Diagnosis {
    var failures = 0

    mutating func note(_ name: String, _ success: Bool, _ detail: String) {
        failures += success ? 0 : 1
        print(success ? "PASS" : "FAIL", name, "·", detail)
    }

    // Match the shape of the conflict marker lookup. Both criteria are new
    // random identifiers and neither query asks for password data.
    mutating func emptyLookup() {
        let service = "example.homer.test." + UUID().uuidString
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: UUID().uuidString,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        let empty = SecItemCopyMatching(query as CFDictionary, nil)
        note("Fresh marker lookup", empty == errSecItemNotFound, "OSStatus \(empty), expected \(errSecItemNotFound)")
        // Repeat with a result parameter in case the status depends
        // on the requested return type. Do not display any results.
        query[kSecReturnAttributes as String] = true
        var unused: CFTypeRef?
        let explicit = SecItemCopyMatching(query as CFDictionary, &unused)
        note(
            "Fresh attribute lookup", explicit == errSecItemNotFound,
            "OSStatus \(explicit), expected \(errSecItemNotFound)")
    }

    // Use only a new temporary directory. Check a fresh URL after creation,
    // then again after publishing a small substitute for an inbox attachment.
    mutating func backupFlag() {
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent("homer-check-\(UUID())", isDirectory: true)
        var stage = "create temporary directory"
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: false)
            defer {
                do { try fm.removeItem(at: folder) } catch { note("Scratch cleanup", false, code(error)) }
            }
            stage = "set backup exclusion"
            var target = folder
            var flags = URLResourceValues()
            flags.isExcludedFromBackup = true
            try target.setResourceValues(flags)
            func reread() throws -> Bool? {
                let fresh = URL(fileURLWithPath: folder.path, isDirectory: true)
                return try fresh.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
            }
            stage = "reread after setting"
            let before = try reread()
            note("Backup exclusion after setting", before == true, before.map(String.init) ?? "unset")
            stage = "write and rename"
            let temporary = folder.appendingPathComponent("example.tmp")
            try Data("example".utf8).write(to: temporary, options: .withoutOverwriting)
            try fm.moveItem(at: temporary, to: folder.appendingPathComponent("example.txt"))
            stage = "reread after rename"
            let after = try reread()
            note("Backup exclusion after rename", after == true, after.map(String.init) ?? "unset")
        } catch {
            note("Backup exclusion", false, "\(stage), \(code(error))")
        }
    }

    // Directly rasterize the two test words. No camera, files, PDF renderer,
    // capture metadata, OCR preprocessing or text fallback is involved.
    mutating func images() {
        let w = 1200
        let h = 512
        guard
            let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            note("Bitmap", false, "Could not draw")
            return
        }
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setFillColor(gray: 0, alpha: 1)
        let phrase = NSAttributedString(
            string: "INVOICE TOTAL",
            attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName(
                    "Helvetica-Bold" as CFString, 102, nil)
            ])
        ctx.textPosition = CGPoint(x: 132, y: 218)
        CTLineDraw(CTLineCreateWithAttributedString(phrase), ctx)
        guard let image = ctx.makeImage() else {
            note("Bitmap", false, "Could not create image")
            return
        }
        // Prove that the input includes both light and dark pixels.
        guard let raw = ctx.data else {
            note("Bitmap", false, "Could not inspect image")
            return
        }
        let pixels = raw.assumingMemoryBound(to: UInt8.self)
        let dark = (0..<(w * h)).reduce(0) { $0 + (pixels[4 * $1] < 100 ? 1 : 0) }
        guard dark > 5000 && dark < w * h / 2 else {
            note("Bitmap", false, "Missing dark letters or background")
            return
        }
        note("Bitmap", true, "Two generated words, \(dark) dark pixels")
        for type in [UTType.jpeg, UTType.heic] {
            let name = type.identifier
            let data = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(data, name as CFString, 1, nil) else {
                note(name, false, "Cannot create image destination")
                continue
            }
            CGImageDestinationAddImage(destination, image, nil)
            guard CGImageDestinationFinalize(destination) else {
                note(name, false, "CGImageDestinationFinalize returned false")
                continue
            }
            guard let source = CGImageSourceCreateWithData(data, nil),
                let result = CGImageSourceCreateImageAtIndex(source, 0, nil)
            else {
                note(name, false, "Could not read generated image")
                continue
            }
            note(name, result.width == w && result.height == h, "\(result.width) by \(result.height)")
        }
        do {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            let results = request.results ?? []
            let words = results.compactMap { $0.topCandidates(1).first?.string.uppercased() }.joined(separator: " ")
            note("Vision", words.contains("INVOICE"), "\(results.count) observations, looking for INVOICE")
        } catch {
            note("Vision", false, code(error))
        }
    }

    // Keep paths, text, identifiers and arbitrary system descriptions out of the report.
    func code(_ error: Error) -> String {
        let value = error as NSError
        return "\(value.domain) \(value.code)"
    }
}

guard CommandLine.arguments.count == 1 else {
    print("No arguments. Use only the built-in examples.")
    exit(2)
}
var run = Diagnosis()
run.emptyLookup()
run.backupFlag()
run.images()
print("\(run.failures) failed checks on this Mac. Run the full package and signed device checks separately.")
exit(run.failures == 0 ? 0 : 1)
