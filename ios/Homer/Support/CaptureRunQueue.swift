import AVFoundation
import Foundation

/// Configure a session once on the main actor, then hand it to this serial queue for
/// blocking starts and stops. No session configuration can overlap a run transition.
/// AVCaptureSession is not Sendable. This wrapper owns only the two run transitions
/// and the queue, and exposes neither the session nor mutable state to its clients.
final class CaptureRunQueue: @unchecked Sendable {
    private let session: AVCaptureSession
    private let queue = DispatchQueue(label: "fm.svetim.homer.capture-run", qos: .userInitiated)

    @MainActor init(configured session: AVCaptureSession) {
        self.session = session
    }

    func start(_ started: @escaping @MainActor @Sendable (Bool) -> Void) {
        queue.async { [self] in
            if !session.isRunning { session.startRunning() }
            let running = session.isRunning
            Task { @MainActor in started(running) }
        }
    }

    func stop() {
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }
}
