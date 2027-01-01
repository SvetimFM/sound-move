import AVFoundation
import HomerData
import SwiftUI

/// The shared still camera for records, paper lists and temporary counts.
/// Return bytes once, or nil for a cancelled or unavailable capture.
struct CameraCaptureView: UIViewControllerRepresentable {
    let onCapture: (Data?) -> Void

    func makeUIViewController(context: Context) -> CameraViewController {
        let controller = CameraViewController()
        controller.onCapture = onCapture
        return controller
    }

    func updateUIViewController(_ uiViewController: CameraViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: CameraViewController, coordinator: ()) {
        controller.stop()
    }
}

/// A minimal full-screen camera UI: a live preview, a shutter button and a close button.
/// Controls stay above the preview and the shutter is disabled until the session runs.
final class CameraViewController: UIViewController {
    var onCapture: ((Data?) -> Void)?

    private let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    /// Keeps the in-flight delegate alive until its one callback fires - `AVCapturePhotoOutput`
    /// does not retain it.
    private var activePhotoDelegate: PhotoCaptureDelegate?
    private var runner: CaptureRunQueue?
    private var rotation: CameraRotation?
    private let shutterButton = UIButton(type: .system)
    private var camera = CameraSessionState()
    private let presence = CameraPresence()
    private var running = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        installControls()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard camera.enter(.authorizing) else { return }
        presence.begin(in: view.window?.windowScene) { [weak self] in
            self?.configureSessionAndStart()
        } closed: { [weak self] reason in
            switch reason {
            case .denied: self?.showAccessDeniedAlert()
            case .unavailable, .restricted: self?.unavailable()
            case .interrupted, .background: self?.close()
            }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        stop()
    }

    func stop() {
        guard camera.enter(.stopped) else { return }
        presence.stop()
        running = false
        shutterButton.isEnabled = false
        rotation?.stop()
        rotation = nil
        runner?.stop()
    }

    private func configureSessionAndStart() {
        guard camera.enter(.preparing) else { return }
        guard configureSession() else { unavailable(); return }
        installPreviewLayer()
        guard let previewLayer, let rotation = CameraRotation(session: session, layer: previewLayer) else {
            unavailable()
            return
        }
        self.rotation = rotation
        runner = CaptureRunQueue(configured: session)
        guard camera.enter(.starting) else { return }
        presence.monitor(view, previewLayer, running: { [weak self] in self?.running == true }, onPreview: { [weak self] in
            guard let self, camera.enter(.preview) else { return }
            shutterButton.isEnabled = true
        })
        runner?.start { [weak self] started in
            guard let self, camera.stage == .starting else { return }
            guard started, presence.permits(viewIfLoaded) else { unavailable(); return }
            rotation.followChanges { [weak self] in self?.unavailable() }
            if camera.stage == .starting { running = true }
        }
    }

    private func unavailable() {
        guard camera.stage != .stopped else { return }
        stop()
        let alert = UIAlertController(title: "Camera unavailable",
            message: "Choose a photo from your library or continue without a photo.", preferredStyle: .alert)
        alert.addAction(.init(title: "Close", style: .default) { [weak self] _ in self?.close() })
        present(alert, animated: true)
    }

    private func showAccessDeniedAlert() {
        guard camera.stage == .authorizing else { return }
        stop()
        let alert = UIAlertController(
            title: "Camera Access Needed",
            message: "Allow camera access to take this photo. You can turn this on in Settings.",
            preferredStyle: .alert,
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in self?.close() })
        alert.addAction(
            UIAlertAction(title: "Open Settings", style: .default) { [weak self] _ in
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
                self?.close()
            }
        )
        present(alert, animated: true)
    }

    private func configureSession() -> Bool {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo

        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let input = try? AVCaptureDeviceInput(device: device),
            session.canAddInput(input)
        else {
            return false
        }
        session.addInput(input)

        guard session.canAddOutput(photoOutput) else { return false }
        session.addOutput(photoOutput)
        return true
    }

    private func installPreviewLayer() {
        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspect
        preview.frame = view.bounds
        view.layer.insertSublayer(preview, at: 0)
        previewLayer = preview
    }

    private func installControls() {
        shutterButton.isEnabled = false
        shutterButton.accessibilityLabel = "Take photo"
        shutterButton.setImage(UIImage(systemName: "circle.inset.filled",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 58)), for: .normal)
        shutterButton.backgroundColor = UIColor.black.withAlphaComponent(0.64)
        shutterButton.layer.cornerRadius = 36
        shutterButton.tintColor = .white
        shutterButton.addTarget(self, action: #selector(capturePhoto), for: .touchUpInside)
        shutterButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(shutterButton)

        let closeButton = UIButton(type: .system)
        closeButton.accessibilityLabel = "Close camera"
        closeButton.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 19)), for: .normal)
        closeButton.backgroundColor = UIColor.black.withAlphaComponent(0.64)
        closeButton.layer.cornerRadius = 22
        closeButton.tintColor = .white
        closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(closeButton)

        NSLayoutConstraint.activate([
            shutterButton.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            shutterButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
            shutterButton.widthAnchor.constraint(equalToConstant: 72),
            shutterButton.heightAnchor.constraint(equalToConstant: 72),

            closeButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            closeButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            closeButton.widthAnchor.constraint(equalToConstant: 44),
            closeButton.heightAnchor.constraint(equalToConstant: 44),
        ])
    }

    @objc private func capturePhoto() {
        guard activePhotoDelegate == nil, shutterButton.isEnabled else { return }
        guard presence.visible(viewIfLoaded, previewLayer) else { unavailable(); return }
        guard camera.enter(.takingPhoto) else { return }
        presence.takingPhoto()
        shutterButton.isEnabled = false
        guard let connection = photoOutput.connection(with: .video), connection.isActive,
              rotation?.preparePhoto(connection) == true else { unavailable(); return }
        let settings = AVCapturePhotoSettings()
        let delegate = PhotoCaptureDelegate { [weak self] data in
            guard let self, self.camera.stage == .takingPhoto else { return }
            self.activePhotoDelegate = nil
            guard self.presence.permits(self.viewIfLoaded) else { self.close(); return }
            guard let data else { self.unavailable(); return }
            self.finish(data)
        }
        activePhotoDelegate = delegate
        photoOutput.capturePhoto(with: settings, delegate: delegate)
    }

    @objc private func close() {
        finish(nil)
    }

    private func finish(_ data: Data?) {
        let deliver = onCapture
        onCapture = nil
        stop()
        deliver?(data)
    }
}

/// Bridges `AVCapturePhotoCaptureDelegate`'s callback - documented to arrive on an arbitrary
/// queue - back to the main actor, where `completion` (and the view controller state it
/// touches) must run. Extracting `completion` into a local constant before entering the `Task`
/// means the task's closure captures a plain `@MainActor` function value and the photo's data
/// (both safe to hand across an isolation boundary), never `self`.
private final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private let completion: @MainActor (Data?) -> Void
    private let lock = NSLock()
    private var bytes: Data?

    init(completion: @escaping @MainActor (Data?) -> Void) {
        self.completion = completion
    }

    /// Fix round 1 item 16 (correctness 4): `error` was previously ignored entirely - a failed
    /// capture (device busy, interrupted, a hardware fault) must not be treated as "no photo was
    /// ever taken" (`onCapture(nil)` closes the camera silently) the same way the user closing
    /// the camera without shooting does, nor pass along whatever `fileDataRepresentation()`
    /// happens to return for a failed capture rather than acting on the error directly.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        lock.withLock { bytes = data }
    }

    /// AVFoundation may fail before processing. The final callback also
    /// covers that case so the shutter never gets stuck waiting for bytes.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
                     error: Error?) {
        let data = lock.withLock { error == nil ? bytes : nil }
        let completion = completion
        Task { @MainActor in
            completion(data)
        }
    }
}
