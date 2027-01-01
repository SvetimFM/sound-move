import Foundation
import Testing

@testable import HomerDomain

@Suite struct LabelScanFlowTests {
    @Test func B2613AndB2614ThePermissionAlertCanCoverAnActiveScene() {
        var flow = LabelScanFlow()
        #expect(flow.phase == .ready)
        flow.start()
        let token = flow.attempt
        flow.start()
        flow.resigned()
        #expect(flow.attempt == token && flow.phase == .requesting)
        flow.permission(nil, for: token, active: false)
        #expect(flow.phase == .authorized && !flow.accepts(token))
        flow.activated()
        #expect(flow.accepts(token))
        flow.resigned()
        flow.activated()
        #expect(flow.phase == .paused && !flow.accepts(token))
    }

    @Test func B2615AndB2616BackgroundSwitchAndPermissionCannotOpenTheReaderAgain() {
        for authorized in [false, true] {
            var flow = LabelScanFlow()
            flow.start()
            let first = flow.attempt
            if authorized { flow.permission(nil, for: first, active: false) }
            flow.pause()
            flow.activated()
            flow.permission(nil, for: first, active: true)
            #expect(flow.phase == .paused)
            flow.start()
            let next = flow.attempt
            flow.permission(.denied, for: first, active: true)
            #expect(flow.phase == .requesting)
            flow.permission(nil, for: next, active: true)
            flow.unavailable(for: first)
            #expect(!flow.accepts(first) && flow.accepts(next))
            flow.unavailable(for: next)
            #expect(flow.phase == .failed(.unavailable) && !flow.accepts(next))
        }
    }

    @Test func B2617ARestrictionHasDifferentNextStepsFromADenial() {
        for problem: LabelScanFlow.Problem in [.denied, .restricted, .unsupported, .unavailable] {
            var flow = LabelScanFlow()
            flow.start()
            let first = flow.attempt
            flow.permission(problem, for: first, active: true)
            flow.permission(nil, for: first, active: true)
            flow.activated()
            #expect(!flow.accepts(first))
            #expect(flow.phase == .failed(problem) && !problem.message.isEmpty)
            flow.start()
            if [.denied, .unavailable].contains(problem) {
                #expect(flow.attempt != first && flow.phase == .requesting)
            } else {
                #expect(flow.phase == .failed(problem))
            }
        }
    }

    @Test func B2618AnUnrelatedLabelIsNeverAcceptedAsACarton() {
        let box = UUID()
        let payload = BoxQRCode.encode(boxId: box)
        for bad in [payload + "\0", payload + "\0unrelated", payload + "\n", " " + payload, "009",
                    "homer:box:" + String(repeating: "0", count: 8192), payload.replacing("-", with: "–")] {
            #expect(BoxQRCode.decode(bad) == nil)
        }
        #expect(BoxQRCode.decode(payload) == box)
    }
}
