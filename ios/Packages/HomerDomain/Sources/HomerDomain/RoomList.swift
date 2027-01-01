import Foundation

/// Source line numbers are safe to display even if the row was rejected.
/// Keep all pasted values and the file's name out of errors.
public struct RoomListError: LocalizedError, Equatable, Sendable {
    public let problem: RoomListProblem
    public let line: Int
    public init(_ problem: RoomListProblem, _ line: Int = 0) {
        self.problem = problem
        self.line = line
    }
    public var errorDescription: String? {
        (line > 0 ? "Line \(line). " : "") + problem.guidance
    }
}

public struct RoomListRow: Identifiable, Hashable, Decodable, Sendable {
    public enum Kind: String, CaseIterable, Decodable, Sendable { case item, box }
    public enum Plan: String, CaseIterable, Decodable, Sendable { case move, donate, sell, storage, discard }
    public let line: Int
    public var room: String
    public var label: String
    public var quantity: Int
    public var fragile: Bool
    public var disposition: Plan
    public var type: Kind

    public var id: Int { line }
    public var countHint: String? { RoomList.countHint(self) }
    public mutating func setQuantity(_ text: String) throws {
        quantity = try RoomList.count(text, line: line)
    }
}

/// User-initiated, local conversion of a checklist or a table. Each physical
/// row keeps its original line number. A malformed last row prevents review
/// of a partial table. No attachment, spreadsheet formulas or automatic sync.
public enum RoomList {
    public enum Format: String, CaseIterable, Sendable, Decodable { case auto, note, csv, tsv }

    public static let limit = RoomListWords.limit
    public static let maxRows = RoomListWords.maxRows
    public static let sample = RoomListWords.sample

    private static let numeric = try! NSRegularExpression(pattern: RoomListWords.noteCount)
    private static let malformed = try! NSRegularExpression(pattern: RoomListWords.brokenCount)
    private static let bullet = try! NSRegularExpression(pattern: RoomListWords.bullet)
    private static let forbidden = try! NSRegularExpression(pattern: RoomListWords.forbidden)
    private static let secret = try! NSRegularExpression(pattern: RoomListWords.secretName, options: .caseInsensitive)
    private static let attached = try! NSRegularExpression(pattern: RoomListWords.attachedX)
    private static let numbered = try! NSRegularExpression(pattern: RoomListWords.numberInName)
    private static let justDigits = try! NSRegularExpression(pattern: #"^[#*\p{Nd} -]+$"#)
    private static let spaces = try! NSRegularExpression(pattern: #"\s+"#)
    private static func full(_ value: String) -> NSRange { NSRange(location: 0, length: value.utf16.count) }
    private static func contains(_ re: NSRegularExpression, _ text: String) -> Bool {
        re.firstMatch(in: text, range: full(text)) != nil
    }
    static func key(_ text: String) -> String {
        let nfc = trim(text).precomposedStringWithCanonicalMapping
        return spaces.stringByReplacingMatches(in: nfc, range: full(nfc), withTemplate: " ").lowercased()
    }
    private static func trim(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private static func checkPlain(_ raw: String, _ line: Int) throws {
        if contains(forbidden, raw) { throw RoomListError(.privateText, line) }
    }
    private static func name(_ raw: String, _ problem: RoomListProblem, _ line: Int, max: Int? = nil) throws -> String {
        try checkPlain(raw, line)
        let value = trim(raw).precomposedStringWithCanonicalMapping
        guard (1...(max ?? (problem == .room ? 60 : 120))).contains(value.unicodeScalars.count) else {
            throw RoomListError(problem, line)
        }
        let norm = value.precomposedStringWithCompatibilityMapping
        guard let first = norm.first, !"=@+-".contains(first),
            MoveTextPrivacy.publicField(value), ClassERedaction.redactClassE(value) == value
        else { throw RoomListError(.privateText, line) }
        return value
    }

    static func count(_ text: String, line: Int) throws -> Int {
        guard (1...3).contains(text.utf8.count), text.utf8.allSatisfy({ (48...57).contains($0) }),
            let n = Int(text), (1...500).contains(n)
        else { throw RoomListError(.quantity, line) }
        return n
    }
    static func countHint(_ row: RoomListRow) -> String? {
        row.type == .item && row.quantity == 1 && contains(numbered, row.label) ? RoomListWords.numberHint : nil
    }

    static func splitLabel(_ name: String, quantity: String, line: Int) throws -> (String, Int) {
        let value = trim(name)
        if contains(malformed, value) { throw RoomListError(.quantity, line) }
        // Check an attached x's suffix too. Keeping the leading number
        // must not hide a credential that used to start at a word boundary.
        if let glued = attached.firstMatch(in: value, range: full(value)) {
            let tail = (value as NSString).substring(with: glued.range(at: 1))
            guard MoveTextPrivacy.publicField(tail), ClassERedaction.redactClassE(tail) == tail,
                  !contains(secret, tail.precomposedStringWithCompatibilityMapping)
            else { throw RoomListError(.privateText, line) }
        }
        let fallback = try quantity.isEmpty ? 1 : count(quantity, line: line)
        guard let match = numeric.firstMatch(in: value, range: full(value)) else { return (value, fallback) }
        let label = (value as NSString).substring(with: match.range(at: 2))
        if label.unicodeScalars.first?.properties.generalCategory == .decimalNumber { return (value, fallback) }
        guard !trim(label).isEmpty else { throw RoomListError(.quantity, line) }
        guard quantity.isEmpty else { throw RoomListError(.twoCounts, line) }
        return (trim(label), try count((value as NSString).substring(with: match.range(at: 1)), line: line))
    }

    public static func validate(_ row: RoomListRow) throws -> RoomListRow {
        try validate(row, pinned: nil)
    }

    /// An existing room has a stable ID and may already be longer than
    /// an imported name. Only new labels are written by quick picks.
    static func validate(_ row: RoomListRow, pinned: RoomProjection?) throws -> RoomListRow {
        var result = row
        let line = row.line
        if let pinned { result.room = pinned.name }
        else { result.room = try name(row.room, .room, line) }
        result.label = try name(row.label, .label, line, max: pinned == nil ? nil : 200)
        // An edited name cannot smuggle a second count past the editor.
        _ = try splitLabel(result.label, quantity: "1", line: line)
        guard (1...500).contains(row.quantity) else { throw RoomListError(.quantity, line) }
        guard row.type != .box || (row.quantity == 1 && row.disposition == .move) else {
            throw RoomListError(.box, line)
        }
        let pair = result.room + " " + result.label
        guard !contains(secret, result.label.precomposedStringWithCompatibilityMapping),
            !contains(secret, result.room.precomposedStringWithCompatibilityMapping),
            !contains(justDigits, result.label) || ClassERedaction.redactClassE(pair) == pair
        else { throw RoomListError(.privateText, line) }
        return result
    }

    private static func record(_ cells: [String: String], line: Int, room: String, type: RoomListRow.Kind) throws
        -> RoomListRow
    {
        let (label, qty) = try splitLabel(cells["label"] ?? "", quantity: cells["quantity"] ?? "", line: line)
        func field(_ k: String, _ fallback: String) -> String {
            guard let value = cells[k], !value.isEmpty else { return fallback }
            return value
        }
        guard let flag = RoomListWords.flags[key(field("fragile", "no"))] else { throw RoomListError(.fragile, line) }
        guard
            let kind = RoomListWords.kinds[key(field("type", type.rawValue))].flatMap(RoomListRow.Kind.init(rawValue:))
        else { throw RoomListError(.kind, line) }
        guard
            let plan = RoomListWords.plans[key(field("disposition", "move"))].flatMap(RoomListRow.Plan.init(rawValue:))
        else { throw RoomListError(.plan, line) }
        return try validate(
            .init(
                line: line, room: field("room", room), label: label, quantity: qty,
                fragile: flag == "yes", disposition: plan, type: kind))
    }
    // CSV quoting is deliberately limited to single-line fields, including
    // doubled quotes. Embedded line breaks have no place in a tag.
    static func cells(_ text: String, separator: Unicode.Scalar, line: Int) throws -> [String] {
        var fields = [String]()
        var quoted = false
        var ended = false
        var value = ""
        var iter = text.unicodeScalars.makeIterator()
        while let ch = iter.next() {
            if quoted {
                if ch != "\"" {
                    value.unicodeScalars.append(ch)
                    continue
                }
                let peek = iter
                if iter.next() == "\"" {
                    value.append("\"")
                } else {
                    iter = peek
                    quoted = false
                    ended = true
                }
            } else if ch == separator {
                fields.append(trim(value))
                value = ""
                ended = false
            } else if ch == "\"" {
                guard !ended && trim(value).isEmpty else { throw RoomListError(.quotes, line) }
                value = ""
                quoted = true
            } else if ended {
                guard ch == " " else { throw RoomListError(.quotes, line) }
            } else {
                value.unicodeScalars.append(ch)
            }
        }
        guard !quoted else { throw RoomListError(.quotes, line) }
        fields.append(trim(value))
        return fields
    }

    public static func decode(_ bytes: Data) throws -> String {
        guard bytes.count <= limit else { throw RoomListError(.size) }
        guard let string = String(data: bytes, encoding: .utf8) else { throw RoomListError(.encoding) }
        return string
    }

    public static func parse(
        _ source: String, format: Format = .auto, room: String = "", type: RoomListRow.Kind = .item
    ) throws -> [RoomListRow] {
        guard source.utf8.count <= limit else { throw RoomListError(.size) }
        var text = source
        if text.unicodeScalars.first == "\u{FEFF}" { text.unicodeScalars.removeFirst() }
        text = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var headings: [String]?
        var rows = [RoomListRow]()
        var separator: Unicode.Scalar?
        var chosen = false
        var place = room
        var heading: Int?
        for (index, part) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let line = index + 1
            let raw = String(part)
            guard raw.utf16.count <= 2048 else { throw RoomListError(.long, line) }
            if !chosen {
                if trim(raw).isEmpty {
                    try checkPlain(raw.replacingOccurrences(of: "\t", with: ""), line)
                    continue
                }
                if format == .tsv || (format == .auto && raw.contains("\t")) {
                    separator = "\t"
                } else if format != .note {
                    if raw.contains(";") && !raw.contains(",") {
                        separator = ";"
                    } else if raw.contains(",") || format == .csv {
                        separator = ","
                    }
                }
                chosen = true
            }
            try checkPlain(separator == "\t" ? raw.replacingOccurrences(of: "\t", with: "") : raw, line)
            let stripped = trim(raw)
            if stripped.isEmpty { continue }
            if let separator {
                let fields = try cells(raw, separator: separator, line: line)
                guard let keys = headings else {
                    let names = fields.compactMap { RoomListWords.columns[key($0)] }
                    guard names.contains("label"), names.count == fields.count, Set(names).count == names.count else {
                        throw RoomListError(.header, line)
                    }
                    headings = names
                    continue
                }
                guard keys.count == fields.count else { throw RoomListError(.columns, line) }
                let values = Dictionary(uniqueKeysWithValues: zip(keys, fields))
                rows.append(try record(values, line: line, room: room, type: type))
            } else {
                if (stripped.hasPrefix("[") && stripped.hasSuffix("]")) || stripped.hasSuffix(":") {
                    if let heading { throw RoomListError(.emptyRoom, heading) }
                    let title = stripped.hasSuffix(":") ? stripped.dropLast() : stripped.dropFirst().dropLast()
                    place = try name(String(title), .room, line)
                    heading = line
                    continue
                }
                heading = nil
                let value = bullet.stringByReplacingMatches(in: stripped, range: full(stripped), withTemplate: "")
                rows.append(try record(["label": value], line: line, room: place, type: type))
            }
            if rows.count > maxRows { throw RoomListError(.rows, line) }
        }
        if let heading { throw RoomListError(.emptyRoom, heading) }
        guard !rows.isEmpty else { throw RoomListError(.empty) }
        return rows
    }
}
