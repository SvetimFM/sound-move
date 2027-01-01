import Foundation
import HomerContracts

public struct OfferRowError: LocalizedError, Sendable, Equatable {
    public let problem: OfferRowProblem
    public let line: Int
    public init(_ problem: OfferRowProblem, _ line: Int = 0) {
        self.problem = problem
        self.line = line
    }
    public var errorDescription: String? { (line > 0 ? "Line \(line). " : "") + problem.message }
}

/// A line is local to this review. Neither free text nor a room name goes
/// into the recorded comparison. A source page is one-based.
public struct OfferRow: Equatable, Identifiable, Sendable {
    public enum Carton: String, Sendable { case all, part }
    public let id: Int
    public let line: Int
    public let page: Int?
    public let text: String
    public let room: String
    public let label: String?
    public let count: Int?
    public let carton: Carton?
    public let issue: OfferRowNote?
    public var place: String {
        if let page, line < 1 { return "Page \(page)" }
        return (page.map { "Page \($0) · " } ?? "") + "Line \(line)"
    }
    public var summary: String {
        guard let label, let count else { return text }
        return "\(count) × \(label)" + (room.isEmpty ? "" : " · \(room)")
    }

    init(
        id: Int, line: Int, page: Int? = nil, text: String, room: String = "", parsed: CountLine?,
        issue: OfferRowNote? = nil
    ) {
        self.id = id
        self.line = line
        self.page = page
        self.text = text
        self.room = room
        self.issue = issue
        label = parsed?.label
        count = parsed?.count
        carton = parsed.flatMap { row in
            if CountLine.carton(row.label) { return .all }
            return row.label.range(of: CountPatterns.cartonPart, options: [.regularExpression, .caseInsensitive]) != nil
                ? .part : nil
        }
    }
}

public enum OfferRows {
    private static let warned = try! NSRegularExpression(pattern: RoomListWords.secretName, options: .caseInsensitive)
    private static let hidden = try! NSRegularExpression(pattern: RoomListWords.forbidden)
    private static let room = try! NSRegularExpression(pattern: #"^[\p{L}\p{N}][\p{L}\p{M}\p{N} #.,'’()/-]*$"#)
    private static func contains(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) != nil
    }
    private static func safe(_ raw: String) -> Bool {
        let compact = CountLine.compact(raw)
        return !contains(hidden, raw.replacingOccurrences(of: "\t", with: ""))
            && !contains(warned, compact)
            && !formula(compact)
            && MoveTextPrivacy.publicField(compact)
    }
    private static func formula(_ value: String) -> Bool {
        guard let first = value.precomposedStringWithCompatibilityMapping.trimmingCharacters(in: .whitespaces).first
        else { return false }
        return "=+@".contains(first)
    }
    private struct Table {
        let separator: Unicode.Scalar
        let keys: [String]

        init?(_ raw: String, line: Int) throws {
            let sep: Unicode.Scalar = raw.contains("\t") ? "\t" : (raw.contains(";") && !raw.contains(",") ? ";" : ",")
            guard raw.unicodeScalars.contains(sep) else { return nil }
            let headings = RoomListWords.columns
            let hints = raw.components(separatedBy: String(sep)).map {
                RoomList.key($0.replacingOccurrences(of: "\"", with: ""))
            }
            guard hints.contains(where: { headings[$0] != nil }) else { return nil }
            guard let fields = try? RoomList.cells(raw, separator: sep, line: line) else {
                throw OfferRowError(.header, line)
            }
            let names = fields.compactMap { headings[RoomList.key($0)] }
            guard names.count == fields.count, Set(names).count == names.count, names.contains("label"),
                names.contains("quantity"),
                names.allSatisfy({ ["label", "room", "quantity"].contains($0) })
            else { throw OfferRowError(.header, line) }
            separator = sep
            keys = names
        }
        func record(_ raw: String, line: Int) throws -> OfferRow {
            let unread = OfferRow(id: line, line: line, text: raw, parsed: nil, issue: .columns)
            guard let cells = try? RoomList.cells(raw, separator: separator, line: line), cells.count == keys.count
            else { return unread }
            guard !cells.contains(where: OfferRows.formula) else { throw OfferRowError(.privacy, line) }
            let source = Dictionary(uniqueKeysWithValues: zip(keys, cells.map(CountLine.compact)))
            let room = source["room"] ?? ""
            guard let label = source["label"], CountLine.valid(label), let qty = source["quantity"],
                (1...6).contains(qty.utf8.count), qty.utf8.allSatisfy({ (48...57).contains($0) }),
                let n = Int(qty), n <= (CountLine.carton(label) ? 100_000 : 10_000),
                room.utf16.count <= 60,
                room.isEmpty || (OfferRows.contains(OfferRows.room, room) && !CountLine.section(room, held: false))
            else { return unread }
            return .init(id: line, line: line, text: raw, room: room, parsed: .init(label: label, count: n))
        }
    }

    /// The next line can be a qualification of the last count even
    /// across a blank line or page boundary. Keep its source visible.
    private static func section(_ text: String, held: Bool, rows: inout [OfferRow], adjacent: Bool = true) -> Bool {
        if adjacent, let last = rows.last, last.issue == nil, CountLine.qualifiesPrevious(text) {
            rows[rows.count - 1] = restricted(last)
        }
        return CountLine.section(text, held: held)
    }
    private static func restricted(_ row: OfferRow) -> OfferRow {
        .init(id: row.id, line: row.line, page: row.page, text: row.text, parsed: nil, issue: .hold)
    }

    public static func parse(_ source: String) throws -> [OfferRow] {
        guard source.utf8.count <= 100_000 else { throw OfferRowError(.size) }
        var text = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if text.first == "\u{feff}" { text.removeFirst() }
        let combined = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard ClassERedaction.redactClassE(combined) == combined else { throw OfferRowError(.privacy) }
        var started = false
        var held = false
        var table: Table?
        var rows = [OfferRow]()
        for (i, rawLine) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let raw = String(rawLine)
            let line = i + 1
            guard raw.utf16.count <= 300 else { throw OfferRowError(.long, line) }
            guard safe(raw) else { throw OfferRowError(.privacy, line) }
            let cleaned = CountLine.compact(raw)
            guard !cleaned.isEmpty else { continue }
            if !started {
                started = true
                table = try Table(raw, line: line)
                if table != nil { continue }
            }
            guard rows.count < 500 else { throw OfferRowError(.rows, line) }
            if let table {
                let item = try table.record(raw, line: line)
                let context = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: ",; \""))
                held = section(context, held: held, rows: &rows)
                rows.append(held && item.issue == nil ? restricted(item) : item)
            } else {
                held = section(cleaned, held: held, rows: &rows)
                let parsed = held ? nil : CountLine.read(cleaned)
                let note: OfferRowNote? = held ? .hold : (parsed == nil ? .read : nil)
                rows.append(
                    .init(
                        id: line, line: line, text: raw.trimmingCharacters(in: .whitespaces), parsed: parsed,
                        issue: note))
            }
        }
        guard !rows.isEmpty else { throw OfferRowError(.empty) }
        return rows
    }

    /// A PDF is an untrusted proposal. Keep only rows with an explicit
    /// count, never a copy of unrelated paragraphs, addresses or contacts.
    /// This path requires a separate review against the visible original.
    static func pdf(_ source: DocumentText) throws -> [OfferRow] {
        guard (1...1000).contains(source.pageCount), source.text.utf8.count <= 800_000,
            SpanNormalization.validatePageSequence(source.text, pageCount: source.pageCount) == nil
        else { throw MoveInputError.reference }
        var rows = [OfferRow]()
        var held = false
        var adjacent = false
        for page in SpanNormalization.splitPages(source.text, preservingEdges: true) {
            try Task.checkCancellation()
            for (i, rawLine) in page.text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
                .enumerated()
            {
                let raw = String(rawLine)
                let cleaned = CountLine.compact(raw)
                guard !cleaned.isEmpty else { continue }
                held = section(cleaned, held: held, rows: &rows, adjacent: adjacent)
                adjacent = false
                guard raw.utf16.count <= 300, let parsed = CountLine.read(cleaned), safe(raw) else { continue }
                adjacent = true
                guard rows.count < 500 else { throw OfferRowError(.rows) }
                rows.append(
                    .init(
                        id: rows.count + 1, line: i + 1, page: page.page,
                        text: raw.trimmingCharacters(in: .whitespaces), parsed: held ? nil : parsed,
                        issue: held ? .hold : nil))
            }
        }
        return rows
    }
}
