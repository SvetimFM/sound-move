import HomerData
import HomerDomain
import SwiftUI

struct CheckSamples: View {
    @State private var session = ScannerCheck.Session()
    @Environment(\.scenePhase) private var activity
    @AccessibilityFocusState private var focused: Bool
    @State private var interrupted = false

    var body: some View {
        CheckPage(title: "Four examples",
                  guide: "Run the same sample check as Homer. The pictures are made here in memory. The camera stays off.") {
            if let value = session.result {
                Text("What this device read")
                    .font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focused).onAppear { focused = true }
                ScannerExampleReadings(value: value)
                Text("The suggestions above apply in Homer. Try the real camera separately, even if all examples matched.")
                CheckButton(title: "Try again", icon: "arrow.clockwise", action: start)
                Button("Clear results") { session.cancel() }.frame(minHeight: 44)
            } else if session.request != nil {
                ProgressView("Checking examples…")
                Button("Stop check") { session.cancel() }.frame(minHeight: 44)
            } else {
                Reading(title: "Printed list",
                        value: ScannerCheck.Line.allCases.map(\.text).joined(separator: "\n"))
                Reading(title: "Carton label", value: "One QR code with a made-up box number.")
                Reading(title: "Two pictures", value: "A test pattern in JPEG and HEIC.")
                if interrupted {
                    Text("The check stopped early. Try again.").foregroundStyle(HomerTheme.warning)
                }
                CheckButton(title: "Run examples", icon: "play.fill", action: start)
            }
        }
        .task(id: session.request) {
            guard let ticket = session.request else { return }
            do {
                let value = try await ScannerExamples.run()
                guard !Task.isCancelled, activity != .background else { return }
                session.receive(value, for: ticket)
            } catch {
                guard !Task.isCancelled, session.request == ticket else { return }
                interrupted = true
                session.cancel()
            }
        }
        .onChange(of: activity) { _, next in if next == .background { session.cancel() } }
        .onDisappear { session.cancel() }
    }

    private func start() {
        guard activity == .active else { return }
        interrupted = false
        focused = false
        session.start()
    }
}
