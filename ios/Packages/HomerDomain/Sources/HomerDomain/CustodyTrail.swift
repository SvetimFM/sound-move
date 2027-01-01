import Foundation
import HomerContracts

public enum CustodyStatus: String, Equatable, Sendable, CaseIterable {
    case matches, unlinked, unsupported, misplaced, malformed, different, missing, wrongPrevious, duplicate
    public var concerns: Bool { self != .matches && self != .unlinked }
    public var title: String {
        switch self {
        case .matches: "Matches saved check"
        case .unlinked: "No original link"
        case .unsupported: "Check format unavailable"
        case .misplaced: "Different move in link"
        case .malformed: "Incomplete link"
        case .different: "Contents differ from saved check"
        case .missing: "Previous step unavailable"
        case .wrongPrevious: "Different previous step"
        case .duplicate: "Several entries at this step"
        }
    }
}

public enum ReceiptComparison: Equatable, Sendable {
    case empty, invalid, unavailable, same, different
    public var message: String {
        switch self {
        case .empty: "Enter the complete H1 reference you kept separately."
        case .invalid: "Use H1- and all 64 letters and digits. Check for missing characters."
        case .unavailable: "There’s no current reference to compare."
        case .same: "The entries used for this reference match. Check the file results and any gaps separately."
        case .different:
            "Different set of records. A new entry, correction, deletion, pending sync or another move can explain this. Check the history and keep both copies."
        }
    }
}

public struct CustodyTrail: Equatable, Sendable {
    public struct Entry: Equatable, Identifiable, Sendable {
        public let id: UUID
        public let title: String
        public let writer: Int
        public let position: Int?
        public let occurredAt: Date
        public let recordedAt: Date?
        public let file: CustodyFile?
        public let status: CustodyStatus
        public var step: String {
            if let position, position > 0 { return "Device \(writer) · step \(position)" }
            return "Device \(writer)"
        }
    }
    private struct Step: Hashable {
        let device: UUID
        let position: Int
    }
    public let household: UUID
    public let move: UUID
    public let entries: [Entry]
    public let writerCount: Int
    public let reference: String?
    public var files: [CustodyFile] { entries.compactMap(\.file) }
    public var concerns: [Entry] { entries.filter(\.status.concerns) }
    public var unlinked: Int { entries.filter { $0.status == .unlinked }.count }
    public var unconfirmed: Int { entries.filter { $0.recordedAt == nil }.count }
    public var matching: Int { entries.filter { $0.status == .matches }.count }

    public init(_ events: [EventEnvelope], in scope: CustodyScope) throws {
        let included = events.filter(scope.includes)
        let writers = Set(included.map(\.deviceId)).sorted { $0.uuidString < $1.uuidString }
        let numbers = Dictionary(uniqueKeysWithValues: writers.enumerated().map { ($0.element, $0.offset + 1) })
        var byStep = [Step: [CustodyLink]]()
        for row in included {
            guard let link = row.custodyLink, link.moveId == scope.move else { continue }
            let key = Step(device: row.deviceId, position: link.position)
            byStep[key, default: []].append(link)
        }

        func status(_ row: EventEnvelope) throws -> CustodyStatus {
            let local = try CustodyEvidence.check(row, move: scope.move)
            guard local == .matches, let link = row.custodyLink else { return local }
            let current = Step(device: row.deviceId, position: link.position)
            guard byStep[current]?.count == 1 else { return .duplicate }
            guard let previous = link.previousSha256 else { return .matches }
            let key = Step(device: row.deviceId, position: link.position - 1)
            guard let older = byStep[key] else { return .missing }
            guard older.count == 1 else { return .duplicate }
            return older.first?.sha256 == previous ? .matches : .wrongPrevious
        }
        self.household = scope.household
        self.move = scope.move
        writerCount = writers.count
        entries = try included.sorted(by: EventOrder.isOrderedBefore).reversed().map { row in
            Entry(
                id: row.id, title: row.evidenceTitle, writer: numbers[row.deviceId] ?? 0,
                position: row.custodyLink?.position, occurredAt: row.occurredAt, recordedAt: row.recordedAt,
                file: CustodyFile(row), status: try status(row))
        }
        reference = try CustodyEvidence.reference(included)
    }

    public var title: String {
        if entries.isEmpty { return "No handoff records yet" }
        if !concerns.isEmpty { return "Review the history" }
        if unlinked > 0 { return "Some entries have no link" }
        return "Saved entries match their checks"
    }
    public var explanation: String {
        if entries.isEmpty { return "Documents, photos, terms and move-day entries will appear here as you save them." }
        var parts = [String]()
        if !concerns.isEmpty {
            parts.append(
                "Some checks could not be confirmed. Deleted entries and pending downloads can leave gaps. Keep your copies and check again after sync."
            )
        }
        if unlinked > 0 {
            parts.append(
                "Older or imported entries may have no original check. They still count toward the current reference.")
        }
        if writerCount > 1 {
            parts.append("Each device keeps its own sequence offline. Device numbers are for this view only.")
        }
        if unconfirmed > 0 { parts.append("Entries without a server time may be local only or waiting for sync.") }
        parts.append(
            "A check compares saved contents. It cannot prove who was there, the condition of a piece, when a photo was taken or whether a claim is valid."
        )
        return parts.joined(separator: " ")
    }
    public static let coverage =
        "Covers saved move photos and documents, terms, checks on offers, reservations, dates, stages, money, tags, box scans, condition and issue records. Inventory edits, private home notes, local tasks and file availability are separate."
    public func compare(_ raw: String) -> ReceiptComparison {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .empty }
        guard text.utf8.count == 67, text.utf8.allSatisfy({ $0 < 128 }), text.uppercased().hasPrefix("H1-"),
            CustodyEvidence.isDigest(String(text.dropFirst(3)).lowercased())
        else { return .invalid }
        guard let reference else { return .unavailable }
        return text.lowercased() == reference.lowercased() ? .same : .different
    }
}
