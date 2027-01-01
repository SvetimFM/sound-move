import AVFoundation
import CoreImage
import HomerData
import SwiftUI
import Vision

/// A live room or carton preview. The AV session belongs to the UI,
/// blocking run transitions go through CaptureRunQueue, and only the
/// serial analysis queue touches the last feature print and still timer.
/// CameraFrameWindow coordinates timestamps across the two queues.
final class WalkthroughCaptureSession: NSObject {
    private let onKeyframe: @Sendable (WalkthroughSample) -> Void
    /// Installed by a single preview lifetime before attach.
    @MainActor var onPreview: @MainActor () -> Void = {}
    @MainActor var onDetail: @MainActor (Bool) -> Void = { _ in }
    @MainActor var onPause: @MainActor () -> Void = {}
    @MainActor var onAccessDenied: @MainActor () -> Void = {}
    @MainActor var onUnavailable: @MainActor () -> Void = {}

    private let session = AVCaptureSession()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let analysisQueue = DispatchQueue(label: "fm.svetim.homer.walkthrough-analysis")
    private let ciContext = CIContext()
    @MainActor private var runner: CaptureRunQueue?
    @MainActor private var camera = CameraSessionState()
    @MainActor private var rotation: CameraRotation?
    @MainActor private let presence = CameraPresence()
    @MainActor private weak var previewView: UIView?
    @MainActor private var running = false
    private let frames = CameraFrameWindow()

    private nonisolated(unsafe) var lastKeyframeFeaturePrint: VNFeaturePrintObservation?
    private nonisolated(unsafe) var hold = WalkthroughHold()

    @MainActor init(onKeyframe: @escaping @Sendable (WalkthroughSample) -> Void) {
        self.onKeyframe = onKeyframe
        super.init()
    }

    @MainActor
    func attach(to view: UIView) {
        guard camera.enter(.authorizing) else { return }
        previewView = view
        presence.begin(in: view.window?.windowScene) { [weak self, weak view] in
            guard let self, let view else { return }
            self.configureSessionAndStart(previewView: view)
        } closed: { [weak self] reason in
            guard let self else { return }
            self.stop()
            switch reason {
            case .denied: self.onAccessDenied()
            case .unavailable, .restricted: self.onUnavailable()
            case .interrupted, .background: self.onPause()
            }
        }
    }

    /// Even a frame analyzed successfully can become stale or arrive
    /// after the UI went away. Check at the last hop before a run.
    @MainActor func take(_ sample: WalkthroughSample) -> Bool {
        guard camera.stage == .preview, presence.visible(previewView, previewView?.layer as? AVCaptureVideoPreviewLayer)
        else { return false }
        return frames.take(sample.captured)
    }

    @MainActor
    func stop() {
        guard camera.enter(.stopped) else { return }
        frames.stop()
        presence.stop()
        running = false
        previewView = nil
        rotation?.stop()
        rotation = nil
        runner?.stop()
    }

    @MainActor
    private func unavailable() {
        guard camera.stage != .stopped else { return }
        stop()
        onUnavailable()
    }

    @MainActor
    private func configureSessionAndStart(previewView: UIView) {
        guard camera.enter(.preparing) else { return }
        guard configureSession(),
            let preview = previewView.layer as? AVCaptureVideoPreviewLayer else { unavailable(); return }
        preview.videoGravity = .resizeAspect
        preview.session = session
        guard let rotation = CameraRotation(session: session, layer: preview, video: videoOutput) else {
            unavailable()
            return
        }
        self.rotation = rotation
        guard camera.enter(.starting) else { return }
        let runner = CaptureRunQueue(configured: session)
        self.runner = runner
        presence.monitor(previewView, preview,
            running: { [weak self] in self?.running == true },
            onPreview: { [weak self] in
                guard let self, camera.enter(.preview), frames.begin() else { return }
                self.onPreview()
            },
            healthy: { [weak self] in
                guard let self, frames.healthy() else { return false }
                onDetail(frames.needsDetail())
                return true
            })
        runner.start { [weak self, weak previewView] started in
            guard let self, self.camera.stage == .starting else { return }
            guard started, self.presence.permits(previewView) else { self.unavailable(); return }
            rotation.followChanges { [weak self] in self?.unavailable() }
            if self.camera.stage == .starting { self.running = true }
        }
    }

    @MainActor
    private func configureSession() -> Bool {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .high

        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input)
        else {
            return false
        }
        session.addInput(input)

        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: analysisQueue)
        guard session.canAddOutput(videoOutput) else { return false }
        session.addOutput(videoOutput)
        return true
    }

    /// Scene-change distance against the *last keyframe*, not the previous analyzed frame -
    /// otherwise a slow pan would never accumulate enough single-frame distance to ever trigger,
    /// since each individual step is tiny. A hold-still timer runs whenever nothing has
    /// triggered a scene change, so a still, unchanging view still produces an occasional
    /// keyframe (useful right after a "hold still" guidance prompt). Runs entirely on
    /// `analysisQueue` - never hops to the main actor, and never needs to.
    private func handleAnalyzedFrame(featurePrint: VNFeaturePrintObservation, sharpness: Double, pixelBuffer: CVPixelBuffer,
                                     now: Date, captured: ContinuousClock.Instant) {
        var trigger: WalkthroughKeyframeTrigger?
        if let lastKeyframeFeaturePrint {
            var distance: Float = 0
            guard (try? featurePrint.computeDistance(&distance, to: lastKeyframeFeaturePrint)) != nil,
                  distance.isFinite, distance >= 0 else {
                hold.reset()
                return
            }
            if WalkthroughKeyframeDecision.isSceneChange(distance: distance) {
                hold.reset()
                trigger = .sceneChange(distance: distance)
            } else {
                trigger = .holdStill(duration: hold.measure(at: captured))
            }
        } else {
            // The first clear view needs no comparison with an older one.
            trigger = .sceneChange(distance: .greatestFiniteMagnitude)
        }

        let clear = !WalkthroughKeyframeDecision.isBlurry(sharpness: sharpness)
        guard frames.analyzed(captured, clear: clear), clear else { return }
        guard WalkthroughKeyframeDecision.shouldCaptureKeyframe(trigger: trigger, sharpness: sharpness) else { return }
        guard let jpegData = jpegData(from: pixelBuffer), !jpegData.isEmpty else {
            frames.stop()
            return
        }
        guard frames.enqueue(captured) else { return }
        lastKeyframeFeaturePrint = featurePrint
        hold.reset()
        let steady: Bool
        if case .holdStill = trigger { steady = true } else { steady = false }
        onKeyframe(.init(jpegData: jpegData, takenAt: now, captured: captured, steady: steady))
    }

    private func jpegData(from pixelBuffer: CVPixelBuffer) -> Data? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        return ciContext.jpegRepresentation(of: ciImage, colorSpace: CGColorSpaceCreateDeviceRGB(), options: [:])
    }
}

extension WalkthroughCaptureSession: AVCaptureVideoDataOutputSampleBufferDelegate {
    /// Documented to arrive on `analysisQueue`, never the main actor. Vision's feature-print
    /// request and the sharpness estimate are both real per-frame work, deliberately kept here
    /// rather than hopped off this queue.
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        // A delayed callback can represent an image taken before a tap.
        // Compare timestamps on the session's own clock. Read the local
        // time first so scheduling latency can only age the frame.
        let received = ContinuousClock.now
        let now = Date()
        guard let clock = session.synchronizationClock else { return }
        let age = (clock.time - sampleBuffer.presentationTimeStamp).seconds
        guard let captured = frames.timestamp(age: age, received: received),
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let date = now.addingTimeInterval(-age)
        guard let sharpness = WalkthroughImageDetail.measure(pixelBuffer) else {
            frames.stop()
            return
        }
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let handler = VNImageRequestHandler(ciImage: ciImage, options: [:])
        let request = VNGenerateImageFeaturePrintRequest()
        guard (try? handler.perform([request])) != nil,
              let featurePrint = request.results?.first as? VNFeaturePrintObservation else {
            hold.reset()
            return
        }
        handleAnalyzedFrame(featurePrint: featurePrint, sharpness: sharpness, pixelBuffer: pixelBuffer,
                            now: date, captured: captured)
    }
}

/// A backing layer tracks UIKit layout even when SwiftUI has not run an update pass.
private final class LivePreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var source: WalkthroughCaptureSession?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { source?.attach(to: self) }
    }
}

struct WalkthroughCameraPreview: UIViewRepresentable {
    let session: WalkthroughCaptureSession

    func makeUIView(context: Context) -> UIView {
        let view = LivePreviewView()
        view.backgroundColor = .black
        view.source = session
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}

    static func dismantleUIView(_ uiView: UIView, coordinator: ()) {
        let preview = uiView as? LivePreviewView
        preview?.source?.stop()
        preview?.source = nil
    }
}
