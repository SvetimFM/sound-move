import AVFoundation
import HomerData
import ImageIO
import SwiftUI
import VisionKit

/// A user-initiated camera presentation. The caller owns the request ID,
/// releases the cover on every outcome and chooses the type of review.
struct DocumentCameraSheet: View {
    enum Outcome {
        case cancelled, failed(DocumentCameraIssue), scanned(DocumentCameraBatch)
    }
    let finish: @MainActor @Sendable (Outcome) -> Void
    @Environment(\.scenePhase) private var activity
    @State private var admission = CameraAdmission()
    @State private var scene = CameraAdmission.Scene.inactive
    @State private var finished = false

    static var supported: Bool {
        #if HOMER_REHEARSAL || targetEnvironment(simulator)
        false
        #else
        VNDocumentCameraViewController.isSupported
        #endif
    }

    var body: some View {
        Group {
            if admission.presenting && !finished && activity == .active {
                DocumentScannerController { outcome in
                    guard admission.presenting, !finished else { return }
                    guard scene == .active, activity == .active, CameraPresence.access == .allowed else {
                        complete(.failed(.interrupted))
                        return
                    }
                    complete(outcome)
                }
                .ignoresSafeArea()
            } else {
                VStack(spacing: HomerTheme.Space.section) {
                    ProgressView("Opening the document camera…")
                    Button("Cancel") { complete(.cancelled) }.frame(minHeight: 44)
                }
            }
        }
        .interactiveDismissDisabled()
        .opacity(activity == .active ? 1 : 0)
        .accessibilityHidden(activity != .active)
        .onChange(of: activity, initial: true) { _, next in
            switch next {
            case .active: scene = .active
            case .inactive: scene = .inactive
            default: scene = .background
            }
            advance()
        }
        .onDisappear { admission.stop() }
    }

    private func advance(returned: Bool = false) {
        guard !finished else { return }
        let access = Self.supported ? CameraPresence.access : .unavailable
        switch admission.advance(scene, access: access, returned: returned) {
        case .wait, .present: break
        case .ask:
            AVCaptureDevice.requestAccess(for: .video) { _ in
                Task { @MainActor in advance(returned: true) }
            }
        case .finish(let issue):
            switch issue {
            case .unavailable: complete(.failed(.unavailable))
            case .interrupted: complete(.failed(.interrupted))
            case .denied: complete(.failed(.denied))
            case .restricted: complete(.failed(.restricted))
            case .background: complete(.cancelled)
            }
        }
    }

    private func complete(_ result: Outcome) {
        guard !finished else { return }
        admission.stop()
        finished = true
        finish(scene == .background ? .cancelled : result)
    }
}

private struct DocumentScannerController: UIViewControllerRepresentable {
    typealias Outcome = DocumentCameraSheet.Outcome
    let finish: @MainActor @Sendable (Outcome) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: VNDocumentCameraViewController, coordinator: Coordinator) {
        coordinator.delivery.stop()
        controller.delegate = nil
    }

    @MainActor final class Coordinator: NSObject, @MainActor VNDocumentCameraViewControllerDelegate {
        let delivery = DocumentCameraDelivery()
        private let finish: @MainActor @Sendable (Outcome) -> Void

        init(finish: @escaping @MainActor @Sendable (Outcome) -> Void) {
            self.finish = finish
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            guard delivery.take() else { return }
            finish(.cancelled)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            guard delivery.take() else { return }
            finish(.failed(.interrupted))
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            guard delivery.take() else { return }
            // Keep the VisionKit object in the UI delegate's isolation.
            // The lazy reader supplies only one page at a time.
            let pages = DocumentCameraBatch(count: scan.pageCount) { index in
                let image = scan.imageOfPage(at: index)
                guard let pixels = image.cgImage else { throw DocumentCameraIssue.missing }
                let orientation: CGImagePropertyOrientation
                switch image.imageOrientation {
                case .up: orientation = .up
                case .down: orientation = .down
                case .left: orientation = .left
                case .right: orientation = .right
                case .upMirrored: orientation = .upMirrored
                case .downMirrored: orientation = .downMirrored
                case .leftMirrored: orientation = .leftMirrored
                case .rightMirrored: orientation = .rightMirrored
                @unknown default: throw DocumentCameraIssue.missing
                }
                return DocumentCameraPicture(pixels, orientation: orientation)
            }
            finish(.scanned(pages))
        }
    }
}
