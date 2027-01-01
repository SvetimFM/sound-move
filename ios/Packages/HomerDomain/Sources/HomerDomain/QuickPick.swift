import Foundation
import HomerContracts

/// Choosing a suggestion is human input. It never describes a camera
/// observation and never asserts that something was packed or received.
public struct QuickPick: Identifiable, Sendable, Hashable {
    public enum Language: String, CaseIterable, Sendable {
        case en = "English"
        case es = "Español"
    }

    public let id: String
    let english: String
    let spanish: String
    public let size: PackedSize
    public let fragile: Bool
    struct Template {
        let english: String
        let spanish: String
        let ids: [String]
    }
    public func name(_ language: Language) -> String {
        language == .es ? spanish : english
    }
    public static func suggestions(for kind: RoomKind) -> [QuickPick] {
        (rooms[kind] ?? rooms[.other])?.ids.compactMap { catalog[$0] } ?? []
    }
    public static func title(_ kind: RoomKind, _ language: Language) -> String {
        guard let template = rooms[kind] ?? rooms[.other] else { return kind.rawValue }
        return language == .es ? template.spanish : template.english
    }
    private static let aliases: [String: String] = {
        var map = [String: String]()
        for pick in catalog.values {
            map[RoomList.key(pick.english)] = pick.id
            map[RoomList.key(pick.spanish)] = pick.id
        }
        return map
    }()
    /// Only catalog translations are equivalent. Keep every actual
    /// label and identity, even when a pair is flagged for review.
    static func duplicateKey(_ label: String) -> String {
        let key = RoomList.key(label)
        if let id = aliases[key] { return "pick|" + id }
        return "name|" + key
    }

    /// A printed reference may be part of a copied label. Compare the
    /// visible wording with and without it. Only a person can decide if
    /// two records refer to the same object. Never merge by a label.
    static func duplicateNames(_ label: String) -> Set<String> {
        var keys: Set<String> = [duplicateKey(label)]
        var name = RoomList.key(label)
        for _ in 0..<4 {
            guard let prefix = name.range(of: #"^(?:(?:item|box) [0-9]{2,4}|phone carton [1-9][0-9]{0,3}) · "#,
                                          options: .regularExpression) else { break }
            if name.hasPrefix("phone carton ") {
                keys.insert(duplicateKey(String(name[prefix].dropLast(3))))
            }
            name = String(name[prefix.upperBound...])
            keys.insert(duplicateKey(name))
        }
        return keys
    }
}

public struct QuickRoomLine: Identifiable, Hashable, Sendable {
    public let id = UUID()
    public var label: String
    public var count: String
    public var size: PackedSize
    public var fragile: Bool
    fileprivate var original: QuickPick?
    fileprivate let originalName: String
    public var isBox: Bool { size == .carton }
    public var quantity: Int? { try? RoomList.count(count, line: 0) }
    public var amount: InventoryLine? {
        guard let quantity, !isBox else { return nil }
        return InventoryLine(label, quantity: quantity, size: size, fragile: fragile)
    }
    public init(_ label: String = "", count: String = "1", size: PackedSize = .medium, fragile: Bool = false) {
        original = nil
        originalName = label
        self.label = label
        self.count = count
        self.size = size
        self.fragile = fragile
    }
    fileprivate init(_ pick: QuickPick, _ language: QuickPick.Language, _ count: String) {
        label = pick.name(language)
        originalName = label
        original = pick
        self.count = count
        size = pick.size
        fragile = pick.fragile
    }
    fileprivate var association: String? {
        guard let original, label == originalName, isBox == (original.size == .carton) else { return nil }
        return original.id
    }
}

/// Counts stay in a draft until explicitly reviewed. A typed invalid
/// number survives editing so it cannot become a silent count of one.
public struct QuickRoom: Sendable, Hashable {
    public let room: RoomProjection
    public private(set) var lines: [QuickRoomLine] = []
    public init(_ room: RoomProjection) { self.room = room }

    public func line(for pick: QuickPick) -> QuickRoomLine? {
        lines.first { $0.association == pick.id }
    }
    public mutating func set(_ pick: QuickPick, language: QuickPick.Language, count: String) {
        let empty = count.isEmpty || (count.utf8.count <= 3 && count.utf8.allSatisfy { $0 == 48 })
        if let index = lines.firstIndex(where: { $0.association == pick.id }) {
            if empty { lines.remove(at: index) } else { lines[index].count = count }
        } else if !empty {
            lines.append(QuickRoomLine(pick, language, count))
        }
    }
    public mutating func step(_ pick: QuickPick, language: QuickPick.Language, by step: Int) throws {
        guard step == -1 || step == 1 else { throw RoomListError(.quantity) }
        var number = 0
        if let line = line(for: pick) {
            guard let exact = line.quantity else { throw RoomListError(.quantity) }
            number = exact
        }
        guard number + step <= 500 else { throw RoomListError(.quantity) }
        set(pick, language: language, count: String(max(0, number + step)))
    }
    public mutating func add(_ line: QuickRoomLine) throws {
        guard !lines.contains(where: { $0.id == line.id }), line.original == nil else { throw RoomListError(.stale) }
        guard lines.count < RoomList.maxRows else { throw RoomListError(.rows) }
        lines.append(line)
    }
    public mutating func change(_ line: QuickRoomLine) throws {
        guard let index = lines.firstIndex(where: { $0.id == line.id }) else { throw RoomListError(.stale) }
        // A renamed pick could be changed back after the resident
        // started another group. Do not link two steppers to one row.
        if let key = line.association, lines.contains(where: { $0.id != line.id && $0.association == key }) {
            lines[index] = line
            lines[index].original = nil
        } else {
            lines[index] = line
        }
    }
    public mutating func remove(_ id: UUID) {
        lines.removeAll { $0.id == id }
    }
    /// Validate only the line just edited. A different unfinished
    /// count must not trap the resident in this editor.
    public func validate(_ entry: QuickRoomLine, on board: MoveBoard) throws {
        var one = QuickRoom(room)
        one.lines = [entry]
        _ = try QuickRoomReview(one, on:board)
    }

    public var summary: String {
        guard !lines.isEmpty else { return "No items selected" }
        var loose = 0
        var boxes = 0
        for line in lines {
            guard let n = line.quantity else { return "Check the counts" }
            if line.isBox { boxes += n } else { loose += n }
        }
        return "\(loose) loose · \(boxes) \(boxes == 1 ? "box" : "boxes")"
    }
}
