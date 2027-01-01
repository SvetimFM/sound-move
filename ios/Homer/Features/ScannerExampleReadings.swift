import Foundation
import HomerDomain
import SwiftUI

/// Share per-reader evidence with the private development build.
/// A full set of matches still tells us nothing about a live camera.
struct ScannerExampleReadings: View {
    let value: ScannerCheck

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            Text("Printed list").font(.headline).accessibilityAddTraits(.isHeader)
            paperResult(value.paper)
            Divider()
            Text("Carton label").font(.headline).accessibilityAddTraits(.isHeader)
            resultLine(labelMessage(value.label), matched: value.label == .matched)
            Divider()
            Text("Picture formats").font(.headline).accessibilityAddTraits(.isHeader)
            resultLine(pictureMessage(value.jpeg, "JPEG"), matched: value.jpeg == .opened)
            resultLine(pictureMessage(value.heic, "HEIC"), matched: value.heic == .opened)
            if value.jpeg != .opened || value.heic != .opened {
                Text("Try a downloaded copy that opens on this device, such as a PNG. Keep your original.")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }
        }.homerSurface()
    }

    @ViewBuilder private func paperResult(_ result: ScannerCheck.TextResult) -> some View {
        switch result {
        case .read(let rows):
            ForEach(ScannerCheck.Line.allCases) { example in
                let match = rows.exact.contains(example)
                let status = match ? "Matched" : rows.uncertain.contains(example) ? "Uncertain reading" : "Check the line"
                resultLine("\(example.text) · \(status)", matched: match)
            }
            if rows.extra > 0 {
                Text("Some readings were extra, unclear or repeated.").font(.subheadline)
            }
            Text(rows.complete
                ? "All three sample lines matched. Always check each item and count."
                : "The example needs a manual check. Correct any real reading before adding items.")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        case .noImage: resultLine("Couldn’t open the sample page. You can type or paste a list.", matched: false)
        case .timeout: resultLine("Reading took too long. Try later or type your list.", matched: false)
        case .busy: resultLine("A page is still being read. Try again shortly.", matched: false)
        case .noLines: resultLine("No usable lines came through. Type or paste the list.", matched: false)
        case .unavailable: resultLine("Apple Vision couldn’t read the sample. Type or paste your list.", matched: false)
        }
    }

    private func labelMessage(_ check: ScannerCheck.QR) -> String {
        switch check {
        case .matched: "Apple Vision read the exact QR code in a sample label."
        case .different: "The sample code didn’t match. Use the printed number."
        case .busy: "An earlier label check is finishing. Try again shortly."
        case .timeout: "The label check timed out. Use the printed number."
        case .unavailable: "Apple Vision couldn’t check this code. Use the printed number."
        case .noImage: "Couldn’t create a sample label. You can still use carton numbers."
        }
    }

    private func pictureMessage(_ result: ScannerCheck.Picture, _ name: String) -> String {
        switch result {
        case .opened: "\(name) · Reopened and matched the test pattern."
        case .encoding: "\(name) · Couldn’t create a test picture. Reading remains untested."
        case .decoding: "\(name) · Couldn’t recover the test pattern."
        case .noImage: "\(name) · No test picture available."
        }
    }

    private func resultLine(_ text: String, matched: Bool) -> some View {
        Label(text, systemImage: matched ? "checkmark.circle" : "exclamationmark.triangle")
            .foregroundStyle(matched ? HomerTheme.ink : HomerTheme.warning)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Shared by privacy, the full-app check and the independent camera kit.
/// The build strings come from the running bundle, never a sample or a household.
struct ScannerBuildLabel: View {
    private var identity: ScannerBuild {
        #if HOMER_CAMERA_CHECK
        let source = ScannerBuild.Product.cameraCheck
        #elseif HOMER_REHEARSAL
        let source = ScannerBuild.Product.rehearsal
        #elseif DEBUG
        let source = ScannerBuild.Product.development
        #else
        let source = ScannerBuild.Product.homer
        #endif
        #if targetEnvironment(simulator)
        let simulator = true
        #else
        let simulator = false
        #endif
        let info = Bundle.main.infoDictionary
        return ScannerBuild(source, simulator: simulator,
                            version: info?["CFBundleShortVersionString"] as? String,
                            build: info?["CFBundleVersion"] as? String,
                            system: ProcessInfo.processInfo.operatingSystemVersion)
    }

    var body: some View {
        let app = identity
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: app.product).font(.subheadline.weight(.semibold))
            Text(verbatim: app.version)
            Text(verbatim: app.build)
            Text(verbatim: app.system)
        }
        .fixedSize(horizontal: false, vertical: true)
        .font(.footnote).monospacedDigit()
        .foregroundStyle(HomerTheme.secondaryInk)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("scanners.build")
    }
}
