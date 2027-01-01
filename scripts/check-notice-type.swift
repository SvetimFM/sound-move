// Check local text shaping, including fallback fonts, for the generated plain-text review file.
// Run only on the blank language draft. See docs/testing/king-county-notice.md.
import CoreText
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(1)
}

guard CommandLine.arguments.count == 2 else { fail("Pass the generated text draft path.") }
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let text = try String(contentsOf: url, encoding: .utf8)
let sections = text.components(separatedBy: "\n\n— — —\n\n")
guard sections.count == 13 else { fail("Expected 13 language sections.") }
let languages = "en es am zh-Hant km ko om pa-Guru ru so ti uk vi".split(separator: " ")
var failures = 0
var total = 0
for (section, language) in zip(sections, languages) {
    let lines = section.split(separator: "\n")
    guard let name = lines.first?.components(separatedBy: " · ").first, lines.count >= 11,
          section.contains("206-296-4692") else { fail("Check for an incomplete draft.") }
    var faces = Set<String>()
    var count = 0
    for (weight, tagged) in [(CTFontUIFontType.system, false), (.emphasizedSystem, false),
                              (.system, true), (.emphasizedSystem, true)] {
        guard let system = CTFontCreateUIFontForLanguage(weight, 18, tagged ? String(language) as CFString : nil) else {
            fail("System font unavailable.")
        }
        for (index, line) in lines.enumerated() {
            var attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): system
            ]
            if tagged {
                attributes[NSAttributedString.Key(kCTLanguageAttributeName as String)] = String(language)
            }
            let input = NSAttributedString(string: String(line), attributes: attributes)
            let runs = CTLineGetGlyphRuns(CTLineCreateWithAttributedString(input)) as! [CTRun]
            if runs.isEmpty { fail("No glyphs in \(name) field \(index + 1).") }
            for run in runs {
                let properties = CTRunGetAttributes(run) as NSDictionary
                let font = properties[kCTFontAttributeName] as! CTFont
                let face = CTFontCopyPostScriptName(font) as String
                faces.insert(face)
                let n = CTRunGetGlyphCount(run)
                var glyphs = [CGGlyph](repeating: 0, count: n)
                CTRunGetGlyphs(run, CFRangeMake(0, n), &glyphs)
                if face.lowercased().contains("lastresort") || glyphs.contains(0) {
                    print("Check \(name), field \(index + 1), \(face).")
                    failures += 1
                }
                count += n
            }
        }
    }
    print("\(name) · \(count) glyphs · \(faces.sorted().joined(separator: ", "))")
    total += count
}
guard failures == 0 else { fail("Missing or last-resort glyphs in \(failures) runs.") }
print("Checked \(total) glyphs across 13 sections in two weights, with and without language tags.")
