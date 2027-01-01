import HomerData
import HomerDomain
import SwiftUI
import UIKit

/// Each resume gets a fresh AV session. A callback from a retired lens
/// cannot operate a later preview or offer an older sample.
@MainActor @Observable final class WalkthroughLens {
    private(set) var camera: WalkthroughCaptureSession?
    private(set) var hasPreview = false
    private(set) var detailHint: String?
    @ObservationIgnored private var announcedDetail = false
    @ObservationIgnored private var samples: Task<Void, Never>?
    @ObservationIgnored private var intake: AsyncStream<WalkthroughSample>.Continuation?

    func refresh(_ run: any CameraIntake, practice: Bool) {
        guard run.sampling, !practice else {
            stop()
            return
        }
        guard camera == nil else { return }
        hasPreview = false
        let (stream, sink) = AsyncStream<WalkthroughSample>.makeStream(bufferingPolicy: .bufferingNewest(CameraFrameWindow.bufferLimit))
        let next = WalkthroughCaptureSession(onKeyframe: { sample in sink.yield(sample) })
        intake = sink
        next.onPreview = { [weak self, weak next] in
            guard let self, let next, self.camera === next else { return }
            self.hasPreview = true
        }
        next.onDetail = { [weak self, weak next] needed in
            guard let self, let next, self.camera === next, self.hasPreview else { return }
            let hint = needed ? CameraFrameWindow.detailHint : nil
            guard self.detailHint != hint else { return }
            self.detailHint = hint
            if let hint, !self.announcedDetail {
                self.announcedDetail = true
                UIAccessibility.post(notification: .announcement, argument: hint)
            }
        }
        next.onPause = { [weak self, weak next, weak run] in
            Task { @MainActor in
                guard let self, let next, self.camera === next else { return }
                self.stop()
                run?.pause()
            }
        }
        next.onAccessDenied = { [weak self, weak next, weak run] in
            Task { @MainActor in
                guard let self, let next, self.camera === next else { return }
                self.stop()
                run?.cameraUnavailable(denied: true)
            }
        }
        next.onUnavailable = { [weak self, weak next, weak run] in
            Task { @MainActor in
                guard let self, let next, self.camera === next else { return }
                self.stop()
                run?.cameraUnavailable(denied: false)
            }
        }
        camera = next
        samples = Task { [weak self, weak next, weak run] in
            for await sample in stream {
                guard !Task.isCancelled, let next, self?.camera === next, let run, run.sampling else { return }
                guard next.take(sample) else { continue }
                run.offer(sample)
            }
        }
    }

    func stop() {
        intake?.finish()
        intake = nil
        samples?.cancel()
        samples = nil
        camera?.stop()
        camera = nil
        hasPreview = false
        detailHint = nil
        announcedDetail = false
    }
}
