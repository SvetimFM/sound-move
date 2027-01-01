import AVFoundation
import HomerDomain
import SwiftUI
import VisionKit

/// VisionKit sends raw detections to the current reader. The domain
/// distinguishes Homer QR codes, mover sticker text and review lists.
/// Neither this delegate nor the permission view records a handoff.
struct BoxScannerView: UIViewControllerRepresentable {
    typealias Mode = LabelScanFlow.Input
    let mode: Mode
    let attempt: UUID
    var onUnavailable: (() -> Void)? = nil
    let onScan: (Mode, String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let types: Set<DataScannerViewController.RecognizedDataType> = switch mode {
        case .batch, .tapQR: [.barcode(symbologies: [.qr])]
        case .sticker: [.text(languages: ["en-US"]), .barcode(symbologies: [.code39, .code93, .code128])]
        }
        let controller = DataScannerViewController(
            recognizedDataTypes: types,
            qualityLevel: .balanced,
            recognizesMultipleItems: true,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: false,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true,
        )
        controller.delegate = context.coordinator
        context.coordinator.start(controller)
        return controller
    }

    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {
        // Keep the controller tied to the attempt that created it, even
        // during a SwiftUI update before the old view is dismantled.
        guard context.coordinator.attempt == attempt, context.coordinator.mode == mode else {
            context.coordinator.stop()
            uiViewController.stopScanning()
            return
        }
        context.coordinator.onScan = onScan
        context.coordinator.onUnavailable = onUnavailable
        context.coordinator.start(uiViewController)
    }

    static func dismantleUIViewController(_ uiViewController: DataScannerViewController, coordinator: Coordinator) {
        uiViewController.delegate = nil
        coordinator.stop()
        uiViewController.stopScanning()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(mode: mode, attempt: attempt, unavailable: onUnavailable, onScan: onScan)
    }

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let mode: Mode
        let attempt: UUID
        var onScan: (Mode, String) -> Void
        var onUnavailable: (() -> Void)?
        var ended = false
        private var opening: Task<Void, Never>?

        init(mode: Mode, attempt: UUID, unavailable: (() -> Void)?, onScan: @escaping (Mode, String) -> Void) {
            self.attempt = attempt
            self.mode = mode
            self.onScan = onScan
            self.onUnavailable = unavailable
        }

        func start(_ scanner: DataScannerViewController) {
            guard !ended, opening == nil, !scanner.isScanning else { return }
            opening = Task { @MainActor [weak self, weak scanner] in
                // SwiftUI may construct a controller before its window
                // exists. Allow the presentation to finish before starting.
                for _ in 0..<30 {
                    guard !Task.isCancelled, self?.ended == false, scanner != nil else { return }
                    if scanner?.viewIfLoaded?.window != nil { break }
                    try? await Task.sleep(for: .milliseconds(100))
                }
                guard !Task.isCancelled, let self, let scanner, !self.ended else { return }
                self.opening = nil
                guard DataScannerViewController.isSupported, DataScannerViewController.isAvailable,
                      self.active(scanner) else { self.unavailable(); return }
                do {
                    if !scanner.isScanning { try scanner.startScanning() }
                } catch { self.unavailable() }
            }
        }

        private func active(_ scanner: DataScannerViewController) -> Bool {
            guard let window = scanner.viewIfLoaded?.window else { return false }
            return !ended && !window.isHidden && window.windowScene?.activationState == .foregroundActive
                && AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        }

        func stop() {
            ended = true
            opening?.cancel()
            opening = nil
        }

        private func unavailable() {
            guard !ended else { return }
            stop()
            onUnavailable?()
        }

        func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            unavailable()
        }

        // A tap is deliberate. Only the separate batch collector sees
        // automatic detections, and it cannot write them to storage.
        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            guard active(dataScanner), mode == .sticker || mode == .tapQR else { return }
            switch item {
            case .text(let value): if mode == .sticker { onScan(.sticker, value.transcript) }
            case .barcode(let code): if let value = code.payloadStringValue { onScan(mode, value) }
            @unknown default: break
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard active(dataScanner), mode == .batch else { return }
            for item in addedItems {
                if case .barcode(let barcode) = item, let payload = barcode.payloadStringValue {
                    onScan(.batch, payload)
                }
            }
        }
    }
}


/// The parent keeps one flow while progress, reader and recovery controls
/// replace each other. Only a deliberate action can start or resume a reader.
struct LabelReaderPanel: View {
    @Binding var flow: LabelScanFlow
    let mode: BoxScannerView.Mode
    let guide: String
    let accessibility: String
    let onRead: (String) -> Void
    @Environment(\.scenePhase) private var scene
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            switch flow.phase {
            case .ready, .paused:
                Button(flow.phase == .ready ? "Start label camera" : "Resume label camera") { flow.start() }
                    .buttonStyle(.bordered).frame(minHeight: 44).accessibilityIdentifier("labels.start")
            case .requesting, .authorized:
                ProgressView("Checking camera access…")
                Button("Cancel camera") { flow.pause() }.frame(minHeight: 44)
            case .failed(let issue):
                Label(issue.message, systemImage: "viewfinder.trianglebadge.exclamationmark")
                    .fixedSize(horizontal: false, vertical: true)
                if issue == .denied, let settings = URL(string: UIApplication.openSettingsURLString) {
                    Button("Open Settings") { openURL(settings) }.frame(minHeight: 44)
                }
                if issue.canRetry {
                    Button("Check camera again") { flow.start() }.frame(minHeight: 44)
                }
            case .reading:
                if scene == .active {
                    let token = flow.attempt
                    Text(guide).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    BoxScannerView(mode: mode, attempt: token, onUnavailable: { flow.unavailable(for: token) }) { source, value in
                        guard scene == .active, flow.accepts(token, from: source, for: mode) else { return }
                        onRead(value)
                    }
                    .id(token)
                    .frame(minHeight: 230, idealHeight: 310, maxHeight: 340)
                    .accessibilityLabel(accessibility)
                    Button("Pause camera") { flow.pause() }
                        .frame(minHeight: 44).accessibilityIdentifier("labels.pause")
                }
            }
        }
        .task(id: flow.attempt) {
            guard flow.phase == .requesting else { return }
            let token = flow.attempt
            let problem = await permission()
            guard !Task.isCancelled else { return }
            flow.permission(problem, for: token, active: scene == .active)
        }
        .onChange(of: scene) { _, next in
            if next == .active { flow.activated() }
            else if next == .background { flow.pause() }
            else { flow.resigned() }
        }
        .onDisappear { flow.pause() }
    }

    private func permission() async -> LabelScanFlow.Problem? {
        #if HOMER_REHEARSAL
        return .unsupported
        #else
        guard DataScannerViewController.isSupported else { return .unsupported }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video) ? nil : .denied
        case .authorized: return nil
        @unknown default: return .unavailable
        }
        #endif
    }
}
