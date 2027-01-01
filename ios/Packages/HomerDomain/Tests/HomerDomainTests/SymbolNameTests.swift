#if os(macOS)
import AppKit
import Testing

/// A misspelled symbol compiles, builds and draws nothing. That is how the
/// emergency help button in five toolbars came to be invisible. Every name
/// written in the app has to exist.
@Suite struct SymbolNameTests {
    @Test func everySymbolNamedInTheAppExists() throws {
        let ios = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var names: [String: String] = [:]
        for folder in ["Homer", "HomerShare", "Packages/HomerDomain/Sources"] {
            let files = try #require(FileManager.default.enumerator(at: ios.appending(path: folder), includingPropertiesForKeys: nil))
            for case let file as URL in files where file.pathExtension == "swift" {
                let text = try String(contentsOf: file, encoding: .utf8)
                for match in text.matches(of: /system(?:Image|Name): "([a-z0-9.]+)"(?! \+)/) {
                    names[String(match.output.1)] = file.lastPathComponent
                }
            }
        }
        for problem in ["wifi.slash", "pause.circle", "clock", "antenna.radiowaves.left.and.right.slash", "doc.questionmark",
                        "arrow.triangle.2.circlepath", "number", "checkmark.circle", "exclamationmark.triangle", "questionmark.circle"] {
            names[problem] = "MoverCheckProblem or MoverReceipt"
        }
        #expect(names.count > 150)
        for (name, file) in names.sorted(by: { $0.key < $1.key }) {
            #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, "\(name) in \(file)")
        }
    }
}
#endif
