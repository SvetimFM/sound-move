import Foundation
import HomerContracts

public enum StickerError: LocalizedError, Equatable {
    case invalid, repeated, collision, excess, stale, confirm, empty, unchanged
    public var errorDescription: String? {
        switch self {
        case .invalid: "Enter the printed number, with an optional short prefix as in A-003. Skip addresses, access codes, phone numbers and QR links."
        case .repeated: "The same sticker appears twice. Check every piece."
        case .collision: "A different line already lists this sticker. Check both and correct the earlier entry first."
        case .excess: "Use at most one paper tag per piece. Check the inventory quantity."
        case .stale: "The line or its stickers changed. Close and check the current list."
        case .confirm: "Confirm that you checked the physical stickers and that these are the only numbers to keep."
        case .empty: "Add a printed sticker number or choose to clear this assignment."
        case .unchanged: "This line already has those sticker numbers."
        }
    }
}

/// A carrier sticker is a short printed identifier. Keep leading zeroes and
/// distinguish a prefix such as R from RED. Never search by suffix, guess
/// transposed digits, interpret a URI or turn a scan into a custody event.
public enum MoverSticker {
    private static let colors: Set<String> = ["RED","BLU","ORG","WHT","GRN","YEL","BLK","PNK","GLD","SLV","BRN","TAN","PUR"]

    public static func read(_ input: String) throws -> String {
        let ascii = input.utf8
        guard (1...24).contains(ascii.count), ascii.allSatisfy({ (32...126).contains($0) }) else { throw StickerError.invalid }
        let value = input.trimmingCharacters(in: .whitespaces).uppercased()
        let prefix = value.prefix { $0.isLetter }
        guard prefix.count <= 2 || colors.contains(String(prefix)) else { throw StickerError.invalid }
        var digits = value.dropFirst(prefix.count)
        if !prefix.isEmpty, digits.first == "-" || digits.first == " " { digits = digits.dropFirst() }
        guard (1...6).contains(digits.count), digits.allSatisfy(\.isNumber) else { throw StickerError.invalid }
        return String(prefix) + digits
    }

    public static func list(_ input: String, quantity: Int) throws -> [String] {
        guard input.utf8.count <= 12_500 else { throw StickerError.excess }
        let parts = input.split(omittingEmptySubsequences: false) { $0 == "," || $0 == "\n" || $0 == "\r\n" }
        var seen = Set<String>(), tags: [String] = []
        for part in parts {
            if part.allSatisfy({ $0 == " " }) { continue }
            guard seen.count < 500 else { throw StickerError.excess }
            let code = try read(String(part))
            guard seen.insert(code).inserted else { throw StickerError.repeated }
            tags.append(code)
        }
        guard tags.count <= quantity else { throw StickerError.excess }
        guard !tags.isEmpty else { throw StickerError.empty }
        return tags
    }
}

public struct StickerSubject: Hashable, Sendable {
    public let id: UUID
    public let kind: MoveTagsRecordedSubject

    public init(_ line: LoadLine) {
        id = line.id
        kind = line.subject == .box ? .box : .item
    }

    public init(_ row: MoveTagsRecorded) {
        id = row.subjectId
        kind = row.subject
    }
}

public struct StickerVersion: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let date: Date
    public let codes: [String]
    public let expected: Int
    public let readable: Bool

    fileprivate init(_ record: MoveRecord<MoveTagsRecorded>) {
        let value = record.value
        id = record.id
        date = record.occurredAt
        expected = value.expected
        let valid = value.codes.count <= 500 ? value.codes.filter { (try? MoverSticker.read($0)) == $0 } : []
        readable = (1...500).contains(value.expected) && value.codes.count <= value.expected &&
            valid == value.codes && Set(valid).count == valid.count && !value.previousIds.contains(id) &&
            Set(value.previousIds).count == value.previousIds.count
        codes = valid
    }

    public var description: String {
        if !readable { return "Review the paper copy" }
        return codes.isEmpty ? "Cleared" : codes.joined(separator: ", ")
    }
}

public struct StickerLine: Identifiable, Equatable, Sendable {
    public let id: StickerSubject
    public let name: String
    public let quantity: Int
    public let versions: [StickerVersion]
    public let history: [UUID]
    public fileprivate(set) var collisions: [String] = []
    public var needsReview: Bool {
        versions.count > 1 || !collisions.isEmpty ||
            versions.contains { !$0.readable || (!$0.codes.isEmpty && $0.expected != quantity) }
    }

    public var codes: [String] {
        guard versions.count == 1, let row = versions.first, row.readable else { return [] }
        return row.codes
    }
    public var summary: String {
        if needsReview { return "Check sticker numbers" }
        if codes.isEmpty { return "Add mover stickers" }
        return codes.count == 1 && quantity == 1 ? "Sticker " + codes[0] : "\(codes.count) of \(quantity) pieces tagged"
    }

    fileprivate init(_ line: LoadLine, records: [MoveRecord<MoveTagsRecorded>]) {
        id = StickerSubject(line)
        name = line.label
        quantity = line.quantity
        history = records.map(\.id)
        var previous = Set<UUID>()
        var existing = Set<UUID>()
        var values: [StickerVersion] = []
        for row in records {
            let version = StickerVersion(row)
            // Only an earlier parent on this line may be superseded. A late
            // sync, a sibling edit or a malformed cycle cannot hide a branch.
            if version.readable {
                previous.formUnion(row.value.previousIds.filter { existing.contains($0) })
            }
            existing.insert(row.id)
            values.append(version)
        }
        versions = values.filter { !previous.contains($0.id) }
    }
}

public enum StickerLookup: Equatable, Sendable {
    case invalid
    case unknown(String)
    case match(String, StickerLine)
    case ambiguous(String, [StickerLine])
}

/// Built once for the list. A hit contains a label and the current paper
/// assignments only. No home address, room, serial, value or claim data.
public struct StickerIndex: Sendable {
    public let lines: [StickerLine]
    public let moveID, householdID: UUID
    private let positions: [StickerSubject: Int]
    private let byCode: [String: Set<StickerSubject>]
    public var conflicts: [StickerLine] { lines.filter(\.needsReview) }

    public init(_ board: MoveBoard) {
        self.init(board, cargo: Reconciliation(board))
    }

    init(_ board: MoveBoard, cargo: Reconciliation) {
        moveID = board.move.id
        householdID = board.move.householdId
        let records = Dictionary(grouping: board.stickers) { StickerSubject($0.value) }
        var entries = [StickerLine]()
        var lookup = [String: Set<StickerSubject>]()
        var keys = [StickerSubject: Int]()
        for line in cargo.lines {
            let subject = StickerSubject(line)
            let row = StickerLine(line, records: records[subject] ?? [])
            keys[subject] = entries.count
            for version in row.versions {
                for tag in version.codes { lookup[tag, default: []].insert(subject) }
            }
            entries.append(row)
        }
        // A cloud download can deliver a tag before the inventory it refers
        // to. Reserve its number until that subject or a tombstone arrives.
        for (subject, pending) in records where keys[subject] == nil {
            for record in pending {
                for tag in StickerVersion(record).codes { lookup[tag, default: []].insert(subject) }
            }
        }
        for tag in lookup.keys.sorted() {
            guard let targets = lookup[tag], targets.count > 1 else { continue }
            for target in targets {
                if let i = keys[target] { entries[i].collisions.append(tag) }
            }
        }
        lines = entries
        byCode = lookup
        positions = keys
    }

    public subscript(_ subject: StickerSubject) -> StickerLine? {
        positions[subject].map { lines[$0] }
    }

    public func lookup(_ input: String) -> StickerLookup {
        guard let value = try? MoverSticker.read(input) else { return .invalid }
        guard let targets = byCode[value], !targets.isEmpty else { return .unknown(value) }
        let rows = targets.compactMap { positions[$0] }.sorted().map { lines[$0] }
        if targets.count == 1, let entry = rows.first, !entry.needsReview { return .match(value, entry) }
        return .ambiguous(value, rows)
    }

    fileprivate func check(_ codes: [String], for key: StickerSubject) throws {
        for code in codes where byCode[code]?.contains(where: { $0 != key }) == true { throw StickerError.collision }
    }
}

public struct StickerReview: Identifiable, Sendable {
    public var id: StickerSubject { line.id }
    public let line: StickerLine
    public let moveID, householdID: UUID
    public var text: String { didSet { checked = false } }
    public var clear = false { didSet { checked = false } }
    public var checked = false

    public init(_ line: StickerLine, index: StickerIndex) {
        self.line = line
        moveID = index.moveID
        householdID = index.householdID
        text = line.codes.joined(separator: "\n")
    }

    public func proposed(in index: StickerIndex) throws -> [String] {
        guard index.moveID == moveID, index.householdID == householdID, index[line.id] == line else { throw StickerError.stale }
        if clear {
            guard !line.history.isEmpty else { throw StickerError.empty }
            return []
        }
        let codes = try MoverSticker.list(text, quantity: line.quantity)
        try index.check(codes, for: line.id)
        return codes
    }

    func payload(in board: MoveBoard) throws -> MoveTagsRecorded {
        let codes = try proposed(in: StickerIndex(board))
        guard checked else { throw StickerError.confirm }
        guard line.needsReview || codes != line.codes else { throw StickerError.unchanged }
        return .init(type: "move.tags_recorded", moveId: moveID, subjectId: id.id, subject: id.kind,
                     expected: line.quantity, previousIds: line.versions.map(\.id), codes: codes)
    }

    public func eraseHistory(in board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        let index = StickerIndex(board)
        guard !line.history.isEmpty, index.moveID == moveID, index.householdID == householdID,
              index[line.id] == line else { throw StickerError.stale }
        return try line.history.enumerated().map { i, entry in
            try board.record(.delete(entry), context: context.part(i))
        }
    }
}
