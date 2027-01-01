import Testing

@testable import HomerData

@Suite struct CameraAdmissionTests {
    @Test(arguments: [true, false])
    func B2811B2812PermissionAndActivationInEitherOrder(returnsFirst: Bool) {
        var admission = CameraAdmission()
        #expect(admission.advance(.inactive, access: .ask) == .wait)
        #expect(admission.advance(.active, access: .ask) == .ask)
        #expect(admission.advance(.active, access: .ask) == .wait)
        #expect(admission.requesting)
        #expect(admission.advance(.inactive, access: .ask) == .wait)
        if returnsFirst {
            #expect(admission.advance(.inactive, access: .allowed, returned: true) == .wait)
            #expect(!admission.presenting)
            #expect(admission.advance(.active, access: .allowed) == .present)
        } else {
            #expect(admission.advance(.active, access: .allowed) == .wait)
            #expect(!admission.presenting)
            #expect(admission.advance(.active, access: .allowed, returned: true) == .present)
        }
        #expect(!admission.requesting)
        #expect(admission.presenting)
        #expect(admission.advance(.active, access: .allowed) == .wait)
        #expect(admission.advance(.active, access: .allowed, returned: true) == .wait)
        #expect(admission.presenting)
    }

    @Test func B2813NoPromptLoopAfterDenialOrUnknownResponse() {
        let denied: [(CameraAdmission.Access, CameraAdmission.Exit)] = [
            (.denied, .denied), (.restricted, .restricted), (.unavailable, .unavailable), (.ask, .unavailable),
        ]
        for (access, reason) in denied {
            var admission = CameraAdmission()
            #expect(admission.advance(.active, access: .ask) == .ask)
            #expect(admission.advance(.inactive, access: access, returned: true) == .wait)
            #expect(admission.advance(.active, access: access) == .finish(reason))
            #expect(!admission.presenting)
            #expect(admission.advance(.active, access: .allowed) == .wait)
        }
    }

    @Test func B2814B2815AlreadyAllowedMustStillBeActive() {
        var admission = CameraAdmission()
        #expect(admission.advance(.inactive, access: .allowed) == .wait)
        #expect(admission.advance(.active, access: .allowed) == .present)
        #expect(admission.advance(.inactive, access: .allowed) == .finish(.interrupted))
        #expect(!admission.presenting)
        #expect(admission.advance(.background, access: .allowed) == .wait)
        #expect(admission.advance(.active, access: .allowed) == .wait)
    }

    @Test func B2816RevokeDuringSetupOrUse() {
        var preparing = CameraAdmission()
        #expect(preparing.advance(.active, access: .ask) == .ask)
        #expect(preparing.advance(.inactive, access: .allowed, returned: true) == .wait)
        #expect(preparing.advance(.active, access: .restricted) == .finish(.restricted))
        var running = CameraAdmission()
        #expect(running.advance(.active, access: .allowed) == .present)
        #expect(running.advance(.active, access: .denied) == .finish(.denied))
        #expect(!running.presenting)
    }

    @Test(arguments: [0, 1, 2, 3])
    func B2822BackgroundAndDismissalAreTerminal(at step: Int) {
        var entry = CameraAdmission()
        if step >= 1 { #expect(entry.advance(.active, access: .ask) == .ask) }
        if step >= 2 { #expect(entry.advance(.inactive, access: .allowed, returned: true) == .wait) }
        if step == 3 { #expect(entry.advance(.active, access: .allowed) == .present) }
        var dismissed = entry
        dismissed.stop()
        #expect(entry.advance(.background, access: .allowed) == .finish(.background))
        #expect(entry == dismissed)
        #expect(entry.advance(.active, access: .allowed, returned: true) == .wait)
        #expect(entry.advance(.active, access: .allowed) == .wait)
        #expect(!entry.requesting && !entry.presenting)
        var fresh = CameraAdmission()
        #expect(fresh.advance(.active, access: .allowed) == .present)
    }
}

extension CameraAdmissionTests {
    @Test func B2815ShutterRequiresSessionAndLayerInSameActiveWindow() {
        let start = ContinuousClock.now
        var check = CameraPreviewCheck(at: start)
        #expect(check.check(active: true, running: true, rendering: false, healthy: false, at: start) == .wait)
        #expect(check.check(active: true, running: false, rendering: true, healthy: false, at: start) == .wait)
        #expect(check.check(active: true, running: true, rendering: true, healthy: false, at: start) == .ready)
        #expect(check.check(active: true, running: true, rendering: true, healthy: true, at: start) == .wait)
        #expect(check.check(active: false, running: true, rendering: true, healthy: true, at: start) == .interrupted)
        #expect(check.check(active: true, running: true, rendering: true, healthy: true, at: start) == .stopped)
    }

    @Test func B2820NoStartAtTheDeadlineOrAfterLossOfPreview() {
        let start = ContinuousClock.now
        let deadline = start + CameraFrameWindow.previewLimit
        var check = CameraPreviewCheck(at: start)
        #expect(check.check(active: true, running: true, rendering: true, healthy: true, at: deadline) == .unavailable)
        #expect(check.check(active: true, running: true, rendering: true, healthy: true, at: deadline) == .stopped)
        for missing in 0..<3 {
            var session = CameraPreviewCheck(at: start)
            #expect(session.check(active: true, running: true, rendering: true, healthy: false, at: start) == .ready)
            #expect(session.check(active: true, running: missing != 0, rendering: missing != 1,
                                  healthy: missing != 2, at: deadline) == .unavailable)
            #expect(session.check(active: true, running: true, rendering: true,
                                  healthy: true, at: deadline) == .stopped)
        }
    }
}
