#if !HOMER_CAMERA_CHECK || !DEBUG || HOMER_REHEARSAL || HOMER_CLOUDKIT_ENTITLED
#error("Camera Check is a separate development build.")
#endif

import HomerData
import HomerDomain
import SwiftUI

@main struct CameraCheckApp: App {
    init() {
        PrivacyCoverWindowController.install(name: "Camera Check")
    }

    var body: some Scene {
        WindowGroup { CheckWindow() }
    }
}

private struct CheckWindow: View {
    @Environment(\.scenePhase) private var activity
    @State private var attempt = UUID()

    var body: some View {
        Group {
            if activity == .background {
                Color.clear.homerScreen()
            } else {
                NavigationStack { StartCheck() }
                    .id(attempt)
                    .opacity(activity == .active ? 1 : 0)
                    .accessibilityHidden(activity != .active)
            }
        }
        .onChange(of: activity) { _, next in
            if next == .background { attempt = UUID() }
        }
    }
}

struct CheckPage<Content: View>: View {
    let title: String
    let guide: String
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                Text(title).font(HomerTheme.display).accessibilityAddTraits(.isHeader)
                Text(guide).fixedSize(horizontal: false, vertical: true)
                content
                Text("Practice only. Leaving this exercise clears the result.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }.homerContent()
        }
        .homerScreen()
        .navigationTitle("Camera Check")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct CheckButton: View {
    let title: String
    let icon: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color(red: 0.07, green: 0.34, blue: 0.25))
        .foregroundStyle(.white)
    }
}

struct Reading: View {
    let title: String
    let value: String
    var warning = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(value).foregroundStyle(warning ? HomerTheme.warning : HomerTheme.secondaryInk)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

private struct StartCheck: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                Label("Homer  /  Device trial", systemImage: "viewfinder")
                    .font(.headline).foregroundStyle(HomerTheme.secondaryInk)
                Text("Check the camera").font(HomerTheme.display).accessibilityAddTraits(.isHeader)
                Text("Use the practice pages and an empty test area. Keep people, mail and personal items out of view.")
                    .fixedSize(horizontal: false, vertical: true)
                Text("No move, upload or saved report. The camera stays off until you ask to use it. Sending this app to the background clears the exercise.")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                #if targetEnvironment(simulator)
                Text("Simulator · Only the generated examples are available. Use a phone or tablet for all camera trials.")
                    .foregroundStyle(HomerTheme.warning)
                #endif
                NavigationLink(destination: CheckSamples()) {
                    route("Run four examples", "Generated pictures only. No camera access.", "doc.text.magnifyingglass")
                        .homerSurface()
                }
                .buttonStyle(.plain)
                Text("On this device").font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                VStack(spacing: 8) {
                    if RoomPlanDeviceSupport.isSupported {
                        NavigationLink(destination: MeasureFurniture()) {
                            route("Measure furniture", "Compare with a tape.", "ruler")
                        }
                    } else {
                        Reading(title: "RoomPlan unavailable",
                                value: "Measurement requires LiDAR and RoomPlan. The other checks work independently.")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Divider()
                    NavigationLink(destination: CheckPaper(kind: .photo)) {
                        route("Take a picture", "Check orientation and detail.", "camera")
                    }
                    Divider()
                    NavigationLink(destination: CheckPaper(kind: .list)) {
                        route("Read one list", "Practice page 2 or 3.", "list.number")
                    }
                    Divider()
                    NavigationLink(destination: CheckPaper(kind: .pair)) {
                        route("Scan two pages", "Practice pages 4 and 5.", "doc.on.doc")
                    }
                    Divider()
                    NavigationLink(destination: ReadATag()) {
                        route("Read a label", "Tap one or collect both practice tags.", "qrcode.viewfinder")
                    }
                    Divider()
                    NavigationLink(destination: WatchThePreview()) {
                        route("Check a live view", "Try a shelf or an empty carton.", "video")
                    }
                }
                .buttonStyle(.plain)
                .homerSurface()
                ScannerBuildLabel()
                Text("Repeat every check in the release candidate. This tool cannot verify item recognition online, syncing or saved inventory.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }.homerContent()
        }
        .navigationTitle("Camera Check")
        .navigationBarTitleDisplayMode(.inline)
        .homerScreen()
    }

    private func route(_ title: String, _ detail: String, _ icon: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon).font(.title3).frame(width: 28).accessibilityHidden(true)
            Reading(title: title, value: detail)
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.caption).accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
