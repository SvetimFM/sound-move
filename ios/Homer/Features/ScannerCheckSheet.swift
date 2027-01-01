import AVFoundation
import HomerData
import HomerDomain
import SwiftUI
import VisionKit

struct ScannerCheckButton: View {
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Label("Check scanning on this device", systemImage: "viewfinder.circle")
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("scanners.open")
        .openSheet(isPresented: $open) { ScannerCheckSheet() }
    }
}

/// Read generated samples through the actual local readers. There is no
/// app environment or capture session here, even in a rehearsal build.
private struct ScannerCheckSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var activity
    @Environment(\.openURL) private var openURL
    @State private var availability: ScannerAvailability?
    @State private var session = ScannerCheck.Session()
    @AccessibilityFocusState private var focus: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    if let result = session.result {
                        results(result)
                    } else {
                        examples
                    }
                    liveAccess
                    shortcuts
                    ScannerBuildLabel()
                }
                .homerContent()
            }
            .id(session.result != nil)
            .homerScreen()
            .navigationTitle("Check scanning")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { session.cancel(); dismiss() }.accessibilityIdentifier("scanners.close")
                }
            }
        }
        .onAppear { refresh() }
        .onDisappear { session.cancel() }
        .onChange(of: activity) { _, next in
            if next == .active { refresh() }
            if next == .background { session.cancel() }
        }
        .task(id: session.request) {
            guard let id = session.request else { return }
            do {
                let result = try await ScannerExamples.run()
                guard !Task.isCancelled, activity != .background, session.request == id else { return }
                session.receive(result, for: id)
            } catch {
                if session.request == id { session.cancel() }
            }
        }
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
            HomerSectionHeading(title: "Try a sample list",
                detail: "Apple Vision will read a picture of these three lines. Homer will also try a sample box label and two picture formats.")
            VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                ForEach(ScannerCheck.Line.allCases) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        Text("\(line.count)").monospacedDigit().bold()
                        Text(line.name)
                    }.font(.title3).accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .homerSurface()
            Label("No camera, library or internet needed. This check keeps no files and adds no items.",
                  systemImage: "hand.raised")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            if session.request == nil {
                Button("Run sample check") { run() }
                    .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("scanners.run")
            } else {
                ProgressView("Checking the examples…").accessibilityIdentifier("scanners.working")
                Button("Stop") { session.cancel() }
                    .frame(minHeight: 44).accessibilityIdentifier("scanners.stop")
            }
        }
    }

    private func run() {
        guard activity == .active else { return }
        focus = false
        session.start()
    }

    private func results(_ value: ScannerCheck) -> some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
            Text("What the samples showed")
                .font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                .accessibilityFocused($focus).accessibilityIdentifier("scanners.results")
                .onAppear { focus = true }
            ScannerExampleReadings(value: value)
            Text("This checks generated examples only. It can’t test the live camera, LiDAR accuracy or your own pictures.")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            Button("Check again") { run() }
                .buttonStyle(.bordered).frame(minHeight: 44).accessibilityIdentifier("scanners.again")
        }
    }

    private var liveAccess: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            HomerSectionHeading(title: "Using the camera")
            #if HOMER_REHEARSAL || targetEnvironment(simulator)
            Text("Check camera support on a physical iPhone or iPad. The simulator can only try the examples.")
            #else
            if let availability {
                Text(availability.cameraMessage)
                if availability.camera == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                    Button("Open Settings") { openURL(url) }.frame(minHeight: 44)
                }
                access("RoomPlan", availability.room)
                Text("Measure furniture on a supported LiDAR device. You can always enter items by hand.")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                access("Document camera", availability.documents)
                Text("Scan a printed inventory page or several pages of paperwork. You can also use a regular photo.")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                access("Live label reader", availability.labels)
                Text("VisionKit reads labels through the camera. If a scan fails, choose Add by printed number in Record handoffs.")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            } else { Text("Checking available tools…") }
            #endif
        }
    }

    private func access(_ name: String, _ condition: ScannerAvailability.Access) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).font(.headline)
            Text(condition.label)
        }.accessibilityElement(children: .combine)
    }

    private var shortcuts: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            Divider()
            HomerSectionHeading(title: "Ways to start",
                detail: "In Rooms & inventory, choose Bring in a list for typing, pasted notes or a printed page.")
            Text("In a room, choose Quick picks for counts. Use a temporary picture or enter quantities without taking a photo.")
            Text("Keep a room photo saves a separate record that can sync with your household. Online recognition requires a separate choice.")
        }
    }

    private func refresh() {
        #if !HOMER_REHEARSAL && !targetEnvironment(simulator)
        let camera: ScannerAvailability.Camera
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: camera = .allowed
        case .notDetermined: camera = .undecided
        case .denied: camera = .denied
        case .restricted: camera = .restricted
        @unknown default: camera = .unavailable
        }
        let labelSupport = DataScannerViewController.isSupported
        availability = ScannerAvailability(
            camera: camera, roomSupport: RoomPlanDeviceSupport.isSupported, labelSupport: labelSupport,
            labelAvailable: labelSupport && camera == .allowed && DataScannerViewController.isAvailable,
            documentSupport: VNDocumentCameraViewController.isSupported)
        #endif
    }
}
