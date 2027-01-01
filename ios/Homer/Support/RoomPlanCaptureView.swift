import AVFoundation
import Foundation
import HomerDomain
import SwiftUI

#if canImport(RoomPlan)
import RoomPlan
#endif

enum RoomPlanDeviceSupport {
    static var practice: Bool {
        #if DEBUG && HOMER_REHEARSAL
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--homer-fake-gateway")
            && (arguments.contains("--homer-practice-roomscan")
                || arguments.contains("--homer-screenshot-roomplan-scan-option"))
        #else
        return false
        #endif
    }

    @MainActor static func cameraPermission() async -> RoomScanGate.Problem? {
        guard isSupported else { return .unsupported }
        if practice { return nil }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return nil
        case .restricted: return .restricted
        case .denied: return .denied
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video) ? nil : .denied
        @unknown default: return .unknown
        }
    }

    static var isSupported: Bool {
        #if HOMER_REHEARSAL
        // The isolated rehearsal never opens a live room camera.
        return practice
        #elseif canImport(RoomPlan)
        return RoomPlanAvailability.shouldOfferScan(isSupported: RoomCaptureSession.isSupported)
        #else
        return false
        #endif
    }
}

#if canImport(RoomPlan)

/// UIKit owns the session. Only the measurement mirror or an allowlisted
/// problem may cross back to the screen. A new attempt gets a new gate.
struct RoomPlanCaptureRepresentable: UIViewRepresentable {
    typealias ResultHandler = @MainActor @Sendable (Result<CapturedRoomMirror, RoomScanGate.Problem>) -> Void
    let finishing: Bool
    let result: ResultHandler

    private func block(_ context: Context) -> RoomScanGate.Problem? {
        guard context.environment.scenePhase == .active else { return .interrupted }
        guard RoomPlanDeviceSupport.isSupported, !RoomPlanDeviceSupport.practice else { return .unsupported }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return nil
        case .restricted: return .restricted
        case .denied, .notDetermined: return .denied
        @unknown default: return .unknown
        }
    }

    func makeUIView(context: Context) -> UIView {
        let coordinator = context.coordinator
        do {
            let camera = try coordinator.gate.open(blockedBy: block(context)) { () -> (RoomCaptureView, RoomCaptureSession)? in
                let view = RoomCaptureView(frame: .zero)
                // Apple declares this property as implicitly unwrapped.
                guard let session = view.captureSession else { return nil }
                return (view, session)
            }
            guard let (view, session) = camera else { return UIView(frame: .zero) }
            coordinator.session = session
            view.delegate = coordinator
            var configuration = RoomCaptureSession.Configuration()
            configuration.isCoachingEnabled = true
            session.run(configuration: configuration)
            return view
        } catch {
            coordinator.report(.failure(error))
            return UIView(frame: .zero)
        }
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if finishing && context.coordinator.gate.finish() {
            context.coordinator.session?.stop()
        }
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        let owesStop = coordinator.gate.cancel()
        (uiView as? RoomCaptureView)?.delegate = nil
        let session = coordinator.session
        coordinator.session = nil
        if owesStop { session?.stop() }
    }

    func makeCoordinator() -> Coordinator { Coordinator(result) }

    // Apple requires NSCoding. This delegate never archives a room.
    @objc(HomerRoomPlanCaptureCoordinator)
    final class Coordinator: NSObject, RoomCaptureViewDelegate {
        let gate = RoomScanGate()
        @MainActor var session: RoomCaptureSession?
        private let result: ResultHandler

        init(_ result: @escaping ResultHandler) { self.result = result }
        required init?(coder: NSCoder) { nil }
        func encode(with coder: NSCoder) {}

        func report(_ outcome: Result<CapturedRoomMirror, RoomScanGate.Problem>) {
            Task { @MainActor [result] in result(outcome) }
        }

        func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
            switch gate.shouldProcess(error.map(Self.problem)) {
            case .ignore: return false
            case .report(let issue):
                report(.failure(issue))
                return false
            case .accept: return true
            }
        }

        func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
            switch gate.didProcess(error.map(Self.problem)) {
            case .ignore: return
            case .report(let issue): report(.failure(issue))
            case .accept: report(.success(CapturedRoomMirror(capturedRoom: processedResult)))
            }
        }

        private static func problem(_ error: Error) -> RoomScanGate.Problem {
            if let issue = error as? RoomCaptureSession.CaptureError {
                switch issue {
                case .deviceNotSupported, .invalidARConfiguration: return .unsupported
                case .worldTrackingFailure: return .tracking
                case .deviceTooHot: return .tooHot
                case .exceedSceneSizeLimit: return .tooLarge
                default: return .unknown
                }
            }
            if let issue = error as? RoomBuilder.BuildError {
                switch issue {
                case .insufficientInput, .invalidInput: return .insufficient
                case .deviceNotSupported: return .unsupported
                case .exceedSceneSizeLimit: return .tooLarge
                default: return .unknown
                }
            }
            return .unknown
        }
    }
}

/// The real, iOS-only adapter from Apple's `CapturedRoom` into HomerDomain's RoomPlan-free mirror
/// (docs/briefs/roomplan-1-capture-per-room.md: "a thin iOS-only adapter"). Every length RoomPlan
/// reports is in meters, kept as-is - `RoomPlanUnitConversion` (HomerDomain) does the one
/// meters -> feet conversion, not this adapter.
///
/// The supplied vectors represent bounding boxes. This adapter assumes
/// local x/y for floor bounds, x/y for surface width/height, and x/z/y
/// for object width/depth/height. Verify the axes independently on a real
/// phone and tablet with a non-square room, table and opening. A box may
/// include space outside a polygon, and cannot establish a clear path.
extension CapturedRoomMirror {
    init(capturedRoom: CapturedRoom) {
        let floors = capturedRoom.floors.prefix(2).map {
            Floor(widthM: Double($0.dimensions.x), lengthM: Double($0.dimensions.y))
        }
        let walls = capturedRoom.walls.map { Self.mirrorSurface(.wall, $0) }
        let doors = capturedRoom.doors.map { Self.mirrorSurface(.door, $0) }
        let windows = capturedRoom.windows.map { Self.mirrorSurface(.window, $0) }
        let openings = capturedRoom.openings.map { Self.mirrorSurface(.opening, $0) }
        let objects = capturedRoom.objects.map { Self.mirrorObject($0) }
        self.init(floors: floors, surfaces: walls + doors + windows + openings, objects: objects)
    }

    private static func mirrorSurface(_ kind: Surface.Kind, _ surface: CapturedRoom.Surface) -> Surface {
        Surface(kind: kind, widthM: Double(surface.dimensions.x), heightM: Double(surface.dimensions.y))
    }

    private static func mirrorObject(_ object: CapturedRoom.Object) -> Object {
        Object(
            category: mirrorCategoryName(object.category), widthM: Double(object.dimensions.x),
            lengthM: Double(object.dimensions.z), heightM: Double(object.dimensions.y),
            confidence: mirrorConfidenceName(object.confidence),
        )
    }

    /// RoomPlan's own category name, lower_snake_case, exactly matching `RoomPlanSummaryMapper`'s
    /// own explicit mapping - a future RoomPlan category this app predates (`@unknown default`,
    /// required here since `CapturedRoom.Object.Category` is a resilient library enum) falls
    /// through to a name `RoomPlanSummaryMapper` itself maps to "other", never crashing or
    /// failing the whole scan over it.
    private static func mirrorCategoryName(_ category: CapturedRoom.Object.Category) -> String {
        switch category {
        case .storage: return "storage"
        case .refrigerator: return "refrigerator"
        case .stove: return "stove"
        case .bed: return "bed"
        case .sink: return "sink"
        case .washerDryer: return "washer_dryer"
        case .toilet: return "toilet"
        case .bathtub: return "bathtub"
        case .oven: return "oven"
        case .dishwasher: return "dishwasher"
        case .table: return "table"
        case .sofa: return "sofa"
        case .chair: return "chair"
        case .fireplace: return "fireplace"
        case .television: return "television"
        case .stairs: return "stairs"
        @unknown default: return "other"
        }
    }

    private static func mirrorConfidenceName(_ confidence: CapturedRoom.Confidence) -> Object.Confidence {
        switch confidence {
        case .high: return .high
        case .medium: return .medium
        case .low: return .low
        @unknown default: return .low
        }
    }
}

#endif
