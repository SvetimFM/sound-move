import HomerData
import SwiftUI
import UIKit

struct WatchThePreview: View {
    @Environment(\.scenePhase) private var activity
    @State private var lens = WalkthroughLens()
    @State private var counter: LocalCounter?
    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        CheckPage(title: "Check a live view",
                  guide: "Hold still on a detailed shelf. Point at a plain wall, then another shelf. The number counts frames chosen on this device.") {
            #if targetEnvironment(simulator)
            Text("Use a physical device for this exercise.")
            #else
            if let counter {
                if let camera = lens.camera, counter.sampling {
                    Button("Stop camera", action: stop)
                        .buttonStyle(.bordered).controlSize(.large).frame(minHeight: 44)
                    WalkthroughCameraPreview(session: camera)
                        .id(ObjectIdentifier(camera))
                        .frame(maxWidth: .infinity, minHeight: 225, idealHeight: 300, maxHeight: 350)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .accessibilityLabel("Camera preview")
                    if !lens.hasPreview { ProgressView("Opening the camera…") }
                    if let hint = lens.detailHint {
                        Label(hint, systemImage: "lightbulb").foregroundStyle(HomerTheme.warning)
                    }
                }
                if lens.hasPreview || !counter.sampling {
                    Reading(title: counter.phase.title,
                            value: "Local frames · \(counter.count)\nFirst or changed view · \(counter.change)\nSteady hold · \(counter.steady)",
                            warning: counter.phase != .listening && counter.phase != .stopped)
                        .accessibilityFocused($focused)
                }
                if !counter.sampling {
                    if counter.count == 0 {
                        Text("No frames came through. Try better light and a detailed object.")
                    }
                    Button("Clear count") { stop(); self.counter = nil }.frame(minHeight: 44)
                }
            }
            if counter?.sampling != true {
                CheckButton(title: "Start live preview", icon: "video", action: start)
            }
            Text("The counter keeps no pictures. A new view or a steady hold can add a frame. A low-detail view may show a hint. No item recognition service is connected.")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            #endif
        }
        .onChange(of: lens.hasPreview) { _, ready in
            if ready { UIAccessibility.post(notification: .announcement, argument: "Live camera preview. Hold still on the shelf.") }
        }
        .onChange(of: counter?.phase) { _, next in
            if let next, next != .listening { focused = true }
        }
        .onChange(of: activity) { _, next in if next == .background { stop(); counter = nil } }
        .onDisappear { stop(); counter = nil }
    }

    private func start() {
        guard activity == .active, counter?.sampling != true else { return }
        focused = false
        let attempt = LocalCounter()
        counter = attempt
        lens.refresh(attempt, practice: false)
    }

    private func stop() {
        counter?.stop()
        lens.stop()
    }
}
