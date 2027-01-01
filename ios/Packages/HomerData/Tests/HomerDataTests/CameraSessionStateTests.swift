import HomerData
import Testing

@Suite struct CameraSessionStateTests {
    @Test func onlyOneOrderMayEnableTheShutter() {
        let path: [CameraSessionState.Stage] = [.authorizing, .preparing, .starting, .preview, .takingPhoto]
        var camera = CameraSessionState()
        for stage in path {
            let current = camera
            for wrong in CameraSessionState.Stage.allCases where wrong != stage && wrong != .stopped {
                #expect(camera.enter(wrong) == false)
                #expect(camera == current)
            }
            #expect(camera.enter(stage) == true)
            #expect(camera.enter(stage) == false)
        }
        #expect(camera.enter(.preview) == false)
        #expect(camera.enter(.stopped) == true)
        #expect(CameraSessionState().stage == .idle)
    }

    @Test func closingAtEveryStageRejectsAllLateCallbacksIncludingASecondClose() {
        var camera = CameraSessionState()
        for stage in CameraSessionState.Stage.allCases where stage != .stopped {
            if stage != .idle { #expect(camera.enter(stage) == true) }
            var interrupted = camera
            #expect(interrupted.enter(.stopped) == true)
            for late in CameraSessionState.Stage.allCases {
                #expect(interrupted.enter(late) == false)
                #expect(interrupted.stage == .stopped)
            }
        }
    }
}
