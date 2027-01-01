import AVFoundation

/// Preview rotation depends on the layer's placement on the display.
/// Saved photos and video-data frames need the independent capture angle.
/// Retain the coordinator only for the lifetime of this camera.
@MainActor
final class CameraRotation: NSObject {
    private let coordinator: AVCaptureDevice.RotationCoordinator
    private weak var preview: AVCaptureConnection?
    private weak var frames: AVCaptureConnection?
    private let usesVideo: Bool
    private var observations: [NSKeyValueObservation] = []
    private var unavailable: (() -> Void)?

    init?(session: AVCaptureSession, layer: AVCaptureVideoPreviewLayer, video: AVCaptureVideoDataOutput? = nil) {
        guard let input = session.inputs.compactMap({ $0 as? AVCaptureDeviceInput }).first else { return nil }
        coordinator = .init(device: input.device, previewLayer: layer)
        preview = layer.connection
        usesVideo = video != nil
        frames = video?.connection(with: .video)
        super.init()
        guard align() else { return nil }
        for name in [AVCaptureSession.runtimeErrorNotification, AVCaptureSession.wasInterruptedNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(interrupted(_:)), name: name, object: session)
        }
    }

    /// Start observing after the initial blocking start returns. The initial
    /// values were applied before start. Reread both after attaching observers
    /// in case the device moved while the camera was opening.
    func followChanges(unavailable: @escaping @MainActor () -> Void) {
        self.unavailable = unavailable
        observations = [
            coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: .new) { [weak self] _, _ in
                Task { @MainActor in self?.refresh() }
            }
        ]
        if usesVideo {
            observations.append(
                coordinator.observe(\.videoRotationAngleForHorizonLevelCapture, options: .new) { [weak self] _, _ in
                    Task { @MainActor in self?.refresh() }
                })
        }
        refresh()
    }

    /// Get the angle at shutter time, even if the last notification is
    /// waiting on the main queue. AVFoundation writes the orientation tag.
    func preparePhoto(_ connection: AVCaptureConnection) -> Bool {
        set(coordinator.videoRotationAngleForHorizonLevelCapture, on: connection)
    }

    private func set(_ angle: CGFloat, on connection: AVCaptureConnection?) -> Bool {
        guard let connection, angle.isFinite, connection.isVideoRotationAngleSupported(angle) else { return false }
        if connection.videoRotationAngle != angle { connection.videoRotationAngle = angle }
        return true
    }

    private func align() -> Bool {
        guard set(coordinator.videoRotationAngleForHorizonLevelPreview, on: preview) else { return false }
        return !usesVideo || set(coordinator.videoRotationAngleForHorizonLevelCapture, on: frames)
    }

    @objc nonisolated private func interrupted(_ notice: Notification) {
        Task { @MainActor [weak self] in
            guard let self, let unavailable else { return }
            stop()
            unavailable()
        }
    }

    private func refresh() {
        guard let unavailable, !align() else { return }
        stop()
        unavailable()
    }

    func stop() {
        unavailable = nil
        NotificationCenter.default.removeObserver(self)
        observations.forEach { $0.invalidate() }
        observations.removeAll()
    }
}
