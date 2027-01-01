import Foundation
import HomerDomain

/// Ephemeral. A result belongs to exactly one presentation. Every
/// cancellation, background event and new input retires its ticket.
public struct CameraTrial<Output> {
    public struct Ticket: Identifiable, Hashable, Sendable {
        public let id = UUID()
    }
    public enum State {
        case idle, opening(Ticket), preparing(Ticket), result(Output), failed(String)
    }
    public private(set) var state: State = .idle

    public init() {}

    public var ticket: Ticket? {
        switch state {
        case .opening(let ticket), .preparing(let ticket): ticket
        default: nil
        }
    }

    public var camera: Ticket? {
        if case .opening(let ticket) = state { return ticket }
        return nil
    }

    public mutating func begin(active: Bool) {
        guard ticket == nil, active else { return }
        state = .opening(Ticket())
    }

    @discardableResult public mutating func prepare(_ ticket: Ticket) -> Bool {
        guard camera == ticket else { return false }
        state = .preparing(ticket)
        return true
    }

    public mutating func receive(_ output: Output, for ticket: Ticket) {
        guard case .preparing(let pending) = state, ticket == pending else { return }
        state = .result(output)
    }

    public mutating func fail(_ message: String, for ticket: Ticket) {
        guard self.ticket == ticket else { return }
        state = .failed(message)
    }

    public mutating func clear() { state = .idle }
}

/// Only the two synthetic markers can produce a name. Never display,
/// retain or navigate to a string read from an unrelated symbol.
public enum CheckMarker: String, CaseIterable, Sendable {
    case a = "8c751a30-10aa-4b12-88fe-0000000000a1"
    case b = "8c751a30-10aa-4b12-88fe-0000000000b2"

    public var label: String { self == .a ? "Tag A" : "Tag B" }

    public static func read(_ value: String) -> Self? {
        guard let id = BoxQRCode.decode(value), BoxQRCode.encode(boxId: id) == value else { return nil }
        return Self(rawValue: id.uuidString.lowercased())
    }
}

/// Keep only an allowlisted description of the practice inventory.
/// No free-form text returned by recognition leaves this function.
public struct PracticeReading: Sendable {
    public enum Sheet: String, Sendable, CaseIterable, Identifiable {
        case english = "English"
        case spanish = "Español"
        public var id: Self { self }
        fileprivate var lines: [String] {
            switch self {
            case .english: ["Chairs", "Lamps", "Mirror", "Chairs", "Plates"]
            case .spanish: ["Sillas", "Lámparas", "Espejo", "Sillas", "Platos"]
            }
        }
    }
    public struct Match: Identifiable, Sendable {
        public let id: Int
        public let word: String
        public let expected: Int?
        public let observed: Int?
        public let sourceLine: Int?
        public var present: Bool { sourceLine != nil }
        public let uncertain: Bool
        public let hasCrop: Bool

        public var message: String {
            if !present { return "Not found" }
            if !hasCrop { return "Couldn’t show this line" }
            if let observed {
                if expected == nil { return "Unexpected number. Check this row." }
                if observed != expected { return "Read \(observed). Check this count." }
                return uncertain ? "Read \(observed). Check this reading." : "Read \(observed)"
            }
            if uncertain { return "Uncertain reading. Check the word and count." }
            return expected == nil ? "No number. Count by hand." : "Count missing"
        }
        public var matches: Bool { present && hasCrop && observed == expected && !uncertain }
    }

    public let matches: [Match]
    public let unrecognized: Int
    public let omitted: Int
    public var expectedOrder: Bool { matches.compactMap(\.sourceLine) == [1, 2, 3, 4, 6] }

    public init(sheet: Sheet, list: PrintedList, visible: Set<Int>) {
        let numbers: [Int?] = [2, 4, nil, 2, 3]
        var remaining = list.rows
        var found: [Match] = []
        for (index, word) in sheet.lines.enumerated() {
            let row = remaining.firstIndex { $0.label.lowercased() == word.lowercased() }
                .map { remaining.remove(at: $0) }
            found.append(Match(id: index, word: word, expected: numbers[index], observed: row?.detectedCount,
                               sourceLine: row.map { $0.id + 1 }, uncertain: row?.uncertain ?? true,
                               hasCrop: row.map { visible.contains($0.id) } ?? false))
        }
        matches = found
        unrecognized = remaining.count
        omitted = list.omitted
    }
}

/// Only practice marker identities and two observations survive a read.
/// Unrelated strings never become labels, links, or entries in history.
public struct PracticeTags: Sendable {
    public enum Method: Sendable, Hashable { case tap, collect }
    public var method: Method = .tap {
        didSet { if method != oldValue { clear() } }
    }
    public var flow = LabelScanFlow() {
        didSet {
            if flow.phase == .requesting && flow.attempt != oldValue.attempt {
                clearReadings()
            }
        }
    }
    public private(set) var markers = Set<CheckMarker>()
    public private(set) var unrelated = false
    public private(set) var repeated = false

    public init() {}

    public var input: LabelScanFlow.Input { method == .tap ? .tapQR : .batch }
    public var hasReading: Bool { !markers.isEmpty || unrelated }
    public var labels: String {
        CheckMarker.allCases.filter(markers.contains).map(\.label).joined(separator: " and ")
    }

    /// A single tap ends the read, including a tap on a different code.
    /// Automatic collection pauses only after both practice tags appear.
    public mutating func read(_ value: String, from source: LabelScanFlow.Input, attempt: UUID) {
        guard flow.accepts(attempt, from: source, for: input) else { return }
        if let tag = CheckMarker.read(value) {
            if !markers.insert(tag).inserted { repeated = true }
        } else {
            unrelated = true
        }
        if method == .tap || markers.count == CheckMarker.allCases.count { flow.pause() }
    }

    public mutating func clear() {
        flow.pause()
        clearReadings()
    }

    private mutating func clearReadings() {
        markers.removeAll()
        unrelated = false
        repeated = false
    }
}
