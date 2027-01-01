import Foundation
import Testing
@testable import HomerDomain

@Suite struct ScannerCheckTests {
    private typealias Access = ScannerAvailability.Access
    private typealias Camera = ScannerAvailability.Camera
    private typealias Match = ScannerCheck.Matches

    @Test func B2661CameraStatusIsNeverProofOfADeviceScan() {
        let cases: [(Camera, Access)] = [
            (.allowed, .supported), (.denied, .off), (.restricted, .restricted),
            (.unavailable, .unavailable), (.undecided, .needsPermission),
        ]
        for (permission, status) in cases {
            for room in [false, true] {
                for labels in [false, true] {
                    for available in [false, true] {
                        for documentSupport in [false, true] {
                            let snapshot = ScannerAvailability(
                                camera: permission, roomSupport: room, labelSupport: labels, labelAvailable: available,
                                documentSupport: documentSupport)
                            #expect(snapshot.camera == permission)
                            #expect(snapshot.room == (room ? status : .unsupported))
                            let live = status == .supported && !available ? Access.unavailable : status
                            #expect(snapshot.labels == (labels ? live : .unsupported))
                            #expect(snapshot.documents == (documentSupport ? status : .unsupported))
                            #expect(!snapshot.cameraMessage.isEmpty && !snapshot.labels.label.isEmpty)
                            #expect(!snapshot.cameraMessage.lowercased().contains("success"))
                        }
                    }
                }
            }
        }
    }

    @Test func B2662AcceptOnlyAnExactVisibleAndUnambiguousSample() throws {
        func check(_ inputs: [String], confidence: Float = 1, visible: Set<Int> = [0, 1, 2, 3]) throws -> Match {
            let list = try PrintedList(inputs.map { .init($0, confidence: confidence) })
            #expect(list.checked.isEmpty)
            return Match(list, visible: visible)
        }
        let page = ScannerCheck.Line.allCases.map(\.text)
        #expect(page == ["2 Chairs", "4 Platos", "3 Lamps"])
        let exact = try check(["4 platos", "3 Lamps", "2 CHAIRS"])
        #expect(exact.complete && exact.exact == [.chairs, .plates, .lamps])
        let missing = try check(page, visible: [0, 2])
        #expect(!missing.complete && missing.exact == [.chairs, .lamps])
        let twice = try check(page + ["2 Chairs"])
        #expect(!twice.complete && twice.exact == [.plates, .lamps])
        let extra = try check(page + ["4 Tables"])
        #expect(!extra.complete && extra.extra == 1)
        let skipped = try check(page + ["0000"])
        #expect(!skipped.complete && skipped.extra == 1)
        let unsure = try check(page, confidence: 0.67)
        #expect(!unsure.complete && unsure.uncertain == [.chairs, .plates, .lamps])
        let mismatch = try check(["3 Chairs", "4 Platos", "Lamps"])
        #expect(!mismatch.complete && mismatch.exact == [.plates])
    }

    @Test func B2663RequireTheOnlyGeneratedCodeAndNothingElse() {
        let intended = UUID()
        let correct = BoxQRCode.encode(boxId: intended)
        #expect(ScannerCheck.QR.compare([correct], with: intended) == .matched)
        let wrong: [[String?]] = [
            [], [nil], ["1"], [BoxQRCode.encode(boxId: UUID())], [correct, nil],
            [correct, correct], [" " + correct], [correct.uppercased()],
        ]
        for option in wrong { #expect(ScannerCheck.QR.compare(option, with: intended) == .different) }
    }

    @Test func B2664AStoppedOrPreviousAttemptCannotReplaceNewResults() throws {
        var session = ScannerCheck.Session()
        #expect(session.request == nil && session.result == nil)
        let result = ScannerCheck(paper: .timeout, label: .matched, jpeg: .opened, heic: .encoding)
        session.start()
        let first = try #require(session.request)
        session.start()
        #expect(session.request == first)
        session.cancel()
        session.receive(result, for: first)
        #expect(session.request == nil && session.result == nil)
        session.start()
        let second = try #require(session.request)
        session.receive(result, for: first)
        #expect(session.request == second && session.result == nil)
        session.receive(result, for: second)
        #expect(session.result == result && session.request == nil)
        session.start()
        #expect(session.result == nil && session.request != nil)
        session.cancel()
        #expect(session.request == nil && session.result == nil)
    }
}

@Suite struct ScannerBuildTests {
    private let os = OperatingSystemVersion(majorVersion: 26, minorVersion: 1, patchVersion: 0)

    @Test func B2933ShowOnlyTheRunningProductAndPlatform() {
        let names: [(ScannerBuild.Product, String)] = [
            (.homer, "Sound Move"), (.development, "Sound Move · Development"),
            (.rehearsal, "Sound Move · Rehearsal"),
            (.cameraCheck, "Camera Check · Private development build")
        ]
        for (source, expected) in names {
            for simulator in [false, true] {
                let label = ScannerBuild(source, simulator: simulator, version: "1.0", build: "1", system: os)
                #expect(label.product == expected + (simulator ? " · Simulator" : ""))
                #expect(label.version == "App version 1.0")
                #expect(label.build == "Build 1")
                #expect(label.system == "OS version 26.1.0")
            }
        }
    }

    @Test func B2934PreserveNumbersWithoutGuessingOrRounding() {
        let patched = OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 3)
        for build in ["1", "000123", "123456789", "10.2.1", "22.01", "0123.0004.0020"] {
            let label = ScannerBuild(.cameraCheck, simulator: false, version: "2.04.1", build: build, system: patched)
            #expect(label.version == "App version 2.04.1")
            #expect(label.build == "Build " + build)
            #expect(label.system == "OS version 27.0.3")
        }
    }

    @Test func B2935MissingOrMalformedValuesAreNeverShownOrFilledFromAReleaseDraft() {
        let cases: [String?] = [nil, "", " ", "0", "0000.1", "-1", "1.2.3.4", ".2", "1.", "1..3",
                                "1.12345", "1234567890", "1,0", "１", "١", "123\n", "🔒", "1\u{200b}",
                                "example@example.invalid", "$(CURRENT_PROJECT_VERSION)", "https://example.invalid"]
        for raw in cases {
            let label = ScannerBuild(.development, simulator: false, version: raw, build: raw, system: os)
            #expect(label.version == "App version unavailable")
            #expect(label.build == "Build unavailable")
            #expect(label.system == "OS version 26.1.0")
        }
        let unknown = OperatingSystemVersion(majorVersion: 27, minorVersion: -1, patchVersion: 0)
        let label = ScannerBuild(.homer, simulator: false, version: "12345", build: "12345", system: unknown)
        #expect(label.version == "App version unavailable")
        #expect(label.build == "Build 12345")
        #expect(label.system == "OS version unavailable")
    }
}
