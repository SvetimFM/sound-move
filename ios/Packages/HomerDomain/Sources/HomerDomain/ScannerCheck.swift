import Foundation

/// These are capability and permission observations, never evidence of a
/// successful scan. Nothing in this snapshot can open or enable a camera.
public struct ScannerAvailability: Equatable, Sendable {
    public enum Camera: Sendable { case allowed, undecided, denied, restricted, unavailable }
    public enum Access: Sendable { case supported, needsPermission, off, restricted, unavailable, unsupported }
    public let camera: Camera
    public let room: Access
    public let labels: Access
    public let documents: Access

    public init(camera: Camera, roomSupport: Bool, labelSupport: Bool, labelAvailable: Bool, documentSupport: Bool) {
        func access(supported: Bool, available: Bool) -> Access {
            guard supported else { return .unsupported }
            switch camera {
            case .allowed: return available ? .supported : .unavailable
            case .undecided: return .needsPermission
            case .denied: return .off
            case .restricted: return .restricted
            case .unavailable: return .unavailable
            }
        }
        self.camera = camera
        room = access(supported: roomSupport, available: true)
        labels = access(supported: labelSupport, available: labelAvailable)
        documents = access(supported: documentSupport, available: true)
    }

    public var cameraMessage: String {
        switch camera {
        case .allowed: "Camera access is on for Sound Move. The camera stays off here."
        case .undecided: "Camera access hasn’t been requested. You can run this check without it."
        case .denied: "Camera access is off. You can allow it in Settings or keep using lists and counts."
        case .restricted: "Camera use is restricted on this device. You can still use lists and counts."
        case .unavailable: "Couldn’t check camera access. You can still use lists and counts."
        }
    }
}

extension ScannerAvailability.Access {
    public var label: String {
        switch self {
        case .supported: "Supported"
        case .needsPermission: "Needs camera permission"
        case .off: "Camera access off"
        case .restricted: "Camera restricted"
        case .unavailable: "Unavailable now"
        case .unsupported: "Not supported here"
        }
    }
}

/// The examples are fixed. A report contains no text returned by Vision,
/// box identifier, household data, image, address or permission token.
public struct ScannerCheck: Equatable, Sendable {
    public enum Line: CaseIterable, Identifiable, Hashable, Sendable {
        case chairs, plates, lamps
        public var id: Self { self }
        public var name: String {
            switch self {
            case .chairs: "Chairs"
            case .plates: "Platos"
            case .lamps: "Lamps"
            }
        }
        public var count: Int {
            switch self {
            case .chairs: 2
            case .plates: 4
            case .lamps: 3
            }
        }
        public var text: String { "\(count) \(name)" }
    }

    public struct Matches: Equatable, Sendable {
        public let exact: Set<Line>
        public let uncertain: Set<Line>
        public let extra: Int
        public var complete: Bool {
            exact.count == Line.allCases.count && uncertain.isEmpty && extra == 0
        }

        /// One match per label and an actual crop to review. A duplicate
        /// with the same name invalidates that line, even if one count fits.
        public init(_ list: PrintedList, visible: Set<Int>) {
            var exact = Set<Line>(), uncertain = Set<Line>()
            for line in Line.allCases {
                let same = list.rows.filter { $0.label.lowercased() == line.name.lowercased() }
                guard same.count == 1, let row = same.first,
                      visible.contains(row.id), row.detectedCount == line.count else { continue }
                if row.uncertain { uncertain.insert(line) } else { exact.insert(line) }
            }
            self.exact = exact
            self.uncertain = uncertain
            extra = list.rows.count + list.omitted - exact.count - uncertain.count
        }
    }

    public enum TextResult: Equatable, Sendable {
        case read(Matches), timeout, busy, noLines, unavailable, noImage
        public init(issue: PrintedListIssue) {
            switch issue {
            case .timeout: self = .timeout
            case .busy: self = .busy
            case .unreadable, .limit: self = .noLines
            case .size, .image: self = .noImage
            default: self = .unavailable
            }
        }
    }

    public enum QR: Equatable, Sendable {
        case matched, different, timeout, busy, unavailable, noImage

        public static func compare(_ values: [String?], with intended: UUID) -> Self {
            guard values.count == 1, let payload = values[0],
                payload == BoxQRCode.encode(boxId: intended), BoxQRCode.decode(payload) == intended
            else { return .different }
            return .matched
        }
    }

    public enum Picture: Sendable { case opened, encoding, decoding, noImage }
    public let paper: TextResult
    public let label: QR
    public let jpeg: Picture
    public let heic: Picture

    public init(paper: TextResult, label: QR, jpeg: Picture, heic: Picture) {
        self.paper = paper
        self.label = label
        self.jpeg = jpeg
        self.heic = heic
    }

    /// No overall "ready" flag. Even a perfect sample says nothing about
    /// a live camera, handwritten text, other image variants or LiDAR.
    public struct Session: Equatable, Sendable {
        public private(set) var request: UUID?
        public private(set) var result: ScannerCheck?
        public init() {}

        public mutating func start() {
            guard request == nil else { return }
            request = UUID()
            result = nil
        }

        public mutating func cancel() {
            request = nil
            result = nil
        }

        public mutating func receive(_ value: ScannerCheck, for ticket: UUID) {
            guard request == ticket else { return }
            request = nil
            result = value
        }
    }
}

/// Only the product family and three numeric fields can reach the local
/// status label. This is for reading back to a tester, never for telemetry.
public struct ScannerBuild: Equatable, Sendable {
    public enum Product: Sendable {
        case homer, development, rehearsal, cameraCheck

        var name: String {
            switch self {
            case .homer: "Sound Move"
            case .development: "Sound Move · Development"
            case .rehearsal: "Sound Move · Rehearsal"
            case .cameraCheck: "Camera Check · Private development build"
            }
        }
    }

    public let product: String
    public let version: String
    public let build: String
    public let system: String

    public init(_ source: Product, simulator: Bool, version: String?, build: String?,
                system: OperatingSystemVersion) {
        self.product = source.name + (simulator ? " · Simulator" : "")
        self.version = "App version " + (Self.number(version) ?? "unavailable")
        self.build = "Build " + (Self.number(build, isBuild: true) ?? "unavailable")
        let os = "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"
        self.system = "OS version " + (Self.number(os) ?? "unavailable")
    }

    // Match the trial sheets. Preserve components exactly. Reject display
    // names, unresolved build settings, URLs, controls and non-ASCII digits.
    private static func number(_ value: String?, isBuild: Bool = false) -> String? {
        guard let value, !value.isEmpty, value.utf8.count <= 14 else { return nil }
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        let width = isBuild && parts.count == 1 ? 9 : 4
        guard (1...3).contains(parts.count),
              parts.allSatisfy({ part in
                  (1...width).contains(part.utf8.count) && part.utf8.allSatisfy { (48...57).contains($0) }
              }), parts[0].contains(where: { $0 != "0" }) else { return nil }
        return value
    }
}
