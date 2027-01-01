import AVFoundation
import HomerData
import UIKit

/// Bind the permission request and live capture to the presenting scene.
/// Other windows may stay active after this one's camera is covered.
@MainActor final class CameraPresence: NSObject {
    private weak var scene: UIScene?
    private var admission = CameraAdmission()
    private var active = false
    private var ready: (() -> Void)?
    private var closed: ((CameraAdmission.Exit) -> Void)?
    private var watch: Task<Void, Never>?

    static var access: CameraAdmission.Access {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .allowed
        case .denied: .denied
        case .restricted: .restricted
        case .notDetermined: .ask
        @unknown default: .unavailable
        }
    }

    func begin(in scene: UIScene?, ready: @escaping () -> Void,
               closed: @escaping (CameraAdmission.Exit) -> Void) {
        guard let scene else { closed(.unavailable); return }
        self.scene = scene
        self.ready = ready
        self.closed = closed
        active = scene.activationState == .foregroundActive
        let center = NotificationCenter.default
        for name in [UIScene.didActivateNotification, UIScene.willDeactivateNotification,
                     UIScene.didEnterBackgroundNotification, UIScene.didDisconnectNotification] {
            center.addObserver(self, selector: #selector(changed(_:)), name: name, object: scene)
        }
        advance()
    }

    @objc private func changed(_ notice: Notification) {
        guard let owner = notice.object as? UIScene, owner === scene else { return }
        active = notice.name == UIScene.didActivateNotification
        if notice.name == UIScene.didEnterBackgroundNotification || notice.name == UIScene.didDisconnectNotification {
            finish(.background)
        } else {
            advance()
        }
    }

    private var activity: CameraAdmission.Scene {
        guard let scene else { return .background }
        switch scene.activationState {
        case .foregroundActive: return active ? .active : .inactive
        case .foregroundInactive: return .inactive
        default: return .background
        }
    }

    private func advance(returned: Bool = false) {
        switch admission.advance(activity, access: Self.access, returned: returned) {
        case .wait: break
        case .ask:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] _ in
                Task { @MainActor [weak self] in self?.advance(returned: true) }
            }
        case .present:
            let start = ready
            ready = nil
            start?()
        case .finish(let issue): finish(issue)
        }
    }

    func permits(_ view: UIView?) -> Bool {
        guard let window = view?.window, let scene, window.windowScene === scene else { return false }
        return admission.presenting && activity == .active && Self.access == .allowed
            && !window.isHidden && view?.isHidden == false
    }

    func visible(_ view: UIView?, _ layer: AVCaptureVideoPreviewLayer?) -> Bool {
        permits(view) && layer?.isPreviewing == true && layer?.bounds.isEmpty == false
    }

    /// A running session is not proof the layer has rendered a frame.
    /// Also cover a start call that never returns. The owner decides how
    /// to handle subsequent preview or analysis loss.
    func monitor(_ view: UIView, _ layer: AVCaptureVideoPreviewLayer,
                 running: @escaping () -> Bool, onPreview: @escaping () -> Void,
                 healthy: @escaping () -> Bool = { true }) {
        var check = CameraPreviewCheck()
        watch?.cancel()
        watch = Task { @MainActor [weak self, weak view, weak layer] in
            while !Task.isCancelled {
                guard let self else { return }
                let next = check.check(active: permits(view), running: running(),
                                       rendering: visible(view, layer), healthy: !check.showing || healthy())
                switch next {
                case .wait: break
                case .ready: onPreview()
                case .stopped: return
                case .interrupted: finish(.interrupted); return
                case .unavailable: finish(.unavailable); return
                }
                try? await Task.sleep(for: .milliseconds(check.showing ? 500 : 100))
            }
        }
    }

    /// A still exposure can interrupt the live layer. Keep listening
    /// for scene changes until the image is delivered or canceled.
    func takingPhoto() {
        watch?.cancel()
        watch = nil
    }

    private func finish(_ reason: CameraAdmission.Exit) {
        let deliver = closed
        stop()
        deliver?(reason)
    }

    func stop() {
        admission.stop()
        NotificationCenter.default.removeObserver(self)
        scene = nil
        active = false
        watch?.cancel()
        watch = nil
        ready = nil
        closed = nil
    }
}
