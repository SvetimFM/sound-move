import Foundation
import HomerContracts

/// A number describes the position of a request in this copy. The ID joins
/// it to its current outcome. Neither a status nor a payment decides a debt.
public struct ExtraRequestHistory: Sendable {
    public struct Row: Sendable {
        public let number: Int
        public let state: MoveIssueUpdatedState

        public var label: String { "Charge \(number)" }
        public var description: String {
            let status = switch state {
            case .open: "Open"
            case .submitted: "Submitted"
            case .resolved: "Resolved"
            case .unrecognized: "Check status"
            }
            return label + " · " + status
        }
    }

    public static let caution = "This history can include repeated or resolved requests. These totals can’t tell you what you owe."
    private let rows: [UUID: Row]
    public let followUp: String?
    public subscript(_ id: UUID) -> Row? { rows[id] }

    public init(_ board: MoveBoard) {
        let ids = board.charges.compactMap { $0.value.kind == .extraRequested ? $0.id : nil }
        self.init(ids) { board.issues[$0]?.value.state ?? .open }
    }

    init(_ book: SeattleBook) {
        let ids = book.entries.compactMap { $0.kind == .extraRequested ? $0.id : nil }
        // Outcome edits come in record order. The reported time may be earlier.
        var latest: [UUID: MoveIssueUpdatedState] = [:]
        for row in book.updates {
            latest[row.entryId] = MoveIssueUpdatedState(rawValue: row.state.rawValue)
        }
        self.init(ids) { latest[$0] ?? .open }
    }

    private init(_ ids: [UUID], state: (UUID) -> MoveIssueUpdatedState) {
        var rows: [UUID: Row] = [:]
        var unresolved = 0
        var labels: [String] = []
        for id in ids where rows[id] == nil {
            let row = Row(number: rows.count + 1, state: state(id))
            rows[id] = row
            if row.state != .resolved {
                unresolved += 1
                if labels.count < 3 { labels.append(row.label) }
            }
        }
        self.rows = rows
        if unresolved > labels.count { labels.append("…") }
        let detail = labels.isEmpty ? "" : " · " + labels.joined(separator: ", ")
        followUp = rows.isEmpty ? nil : "\(unresolved) of \(rows.count)" + detail
    }
}

/// A directory entry only carries what can appear in the list. It cannot
/// search private prose, a linked seller or an earlier corrected account.
public struct IncidentDirectory: Sendable {
    public enum Kind: String, Hashable, Sendable, CaseIterable {
        case release, extra, item

        public var label: String {
            switch self {
            case .release: "Delivery"
            case .extra: "Extra charges"
            case .item: "Items"
            }
        }
    }

    public struct Row: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let kind: Kind
        public let state: MoveIssueUpdatedState
        public let recorded: Date
        public let label: String
        public let title: String
        public let room: String
        let number: Int?
        let box: Bool
    }

    public struct Filter: Hashable, Sendable {
        public var query: String
        public var kind: Kind?
        public var state: MoveIssueUpdatedState?
        public var page: Int
        public var applied: Bool { !query.isEmpty || kind != nil || state != nil }

        public init(query: String = "", kind: Kind? = nil, state: MoveIssueUpdatedState? = nil, page: Int = 0) {
            self.query = query
            self.kind = kind
            self.state = state
            self.page = page
        }
    }

    public struct Results: Sendable {
        public let filter: Filter
        public let reset: Bool
        public let count: Int
        public let total: Int
        public let pages: Int
        public let first: Int
        public let last: Int
        public let rows: [Row]

        public var description: String {
            guard count > 0 else { return "No matching reports" }
            let subset = count == total ? "" : count == 1 ? " match" : " matches"
            let page = pages < 2 ? "" : " · Page \(filter.page + 1) of \(pages)"
            return "\(first)–\(last) of \(count)" + subset + page
        }
    }

    public static let inlineLimit = 4
    public static let pageSize = 12
    public let rows: [Row]

    init(rows: [Row]) {
        self.rows = rows
    }

    public init(board: MoveBoard, reports: [MoveIncident]) {
        let requests = ExtraRequestHistory(board)
        let contacts = Dictionary(grouping: board.releaseContacts, by: { $0.value.reportId })
        let reportNumbers = Dictionary(
            board.releases.enumerated().map { ($0.element.id, $0.offset + 1) }, uniquingKeysWith: { first, _ in first })
        rows = reports.map { record in
            let id = record.id
            let state = board.issues[id]?.value.state ?? .open
            switch record {
            case .release(let source):
                let number = reportNumbers[id]
                let changes = Set((contacts[id] ?? []).map { $0.value.contact.kind })
                let title = DeliveryNotice(kind: source.value.report.kind, updates: changes, state: state).title
                return Row(
                    id: id, kind: .release, state: state, recorded: record.at,
                    label: number.map { "Report \($0)" } ?? "Delivery report",
                    title: title, room: "", number: number, box: false)
            case .charge:
                let number = requests[id]?.number
                return Row(
                    id: id, kind: .extra, state: state, recorded: record.at,
                    label: number.map { "Charge \($0)" } ?? "Extra charge",
                    title: "Extra charge requested", room: "", number: number, box: false)
            case .condition(let line, _):
                let nativeBox = line.subject == .box
                let number = nativeBox ? Int(line.label.dropFirst(4)) : PieceSearch.labelNumber(line.label)
                let box = nativeBox || (number != nil && line.label.hasPrefix("Box "))
                return Row(
                    id: id, kind: .item, state: state, recorded: record.at, label: box ? "Box" : "Item",
                    title: record.title, room: line.room, number: number, box: box)
            }
        }
    }

    public func results(_ filter: Filter = .init(), keeping target: UUID? = nil) -> Results {
        let match = Search(filter.query)
        var subset = rows.filter {
            (filter.kind == nil || $0.kind == filter.kind) && (filter.state == nil || $0.state == filter.state)
                && match.includes($0)
        }
        var position = target.flatMap { id in subset.firstIndex { $0.id == id } }
        var active = filter
        var reset = false
        if let target, position == nil, let actual = rows.firstIndex(where: { $0.id == target }) {
            position = actual
            subset = rows
            active = Filter()
            reset = true
        }
        let width = Self.pageSize
        let pages = (subset.count + width - 1) / width
        active.page = position.map { $0 / width } ?? max(0, min(active.page, pages - 1))
        let start = active.page * width
        let end = min(start + width, subset.count)
        return Results(
            filter: active, reset: reset, count: subset.count, total: rows.count, pages: pages,
            first: subset.isEmpty ? 0 : start + 1, last: end, rows: Array(subset[start..<end]))
    }

    private enum Search {
        case invalid
        case number(Int, Kind?)
        case piece(PieceSearch)
        case words([String])

        init(_ input: String) {
            guard input.utf16.prefix(121).count <= 120 else {
                self = .invalid
                return
            }
            let name = PieceSearch.fold(input)
            for (prefix, kind) in [("report", Kind.release), ("charge", Kind.extra)] where name.hasPrefix(prefix) {
                var suffix = name.dropFirst(prefix.count).drop(while: { $0 == " " })
                if suffix.first == "#" { suffix = suffix.dropFirst() }
                if !suffix.isEmpty && suffix.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }) {
                    guard let n = Int(suffix), n > 0 else {
                        self = .invalid
                        return
                    }
                    self = .number(n, kind)
                    return
                }
            }
            let tag = PieceSearch(name)
            if tag.isInvalid {
                self = .invalid
            } else if tag.numbered {
                let digits = name.hasPrefix("#") ? name.dropFirst() : name[...]
                if let n = Int(digits) { self = .number(n, nil) } else { self = .piece(tag) }
            } else {
                self = .words(name.split(separator: " ").map(String.init))
            }
        }

        func includes(_ row: Row) -> Bool {
            switch self {
            case .invalid: return false
            case .number(let n, let kind):
                return (kind == nil || row.kind == kind) && n == row.number
            case .piece(let tag):
                return row.kind == .item
                    && tag.includes(.init(box: row.box, number: row.number, label: row.label, room: row.room))
            case .words(let terms):
                if terms.isEmpty { return true }
                let visible = PieceSearch.fold(row.label + " " + row.title + " " + row.room)
                return terms.allSatisfy { visible.contains($0) }
            }
        }
    }
}

extension MoveBoard {
    /// Extra requests have their own sequence. Deposits, payments and refunds
    /// do not change it. Recheck the local number against the current list.
    public func chargeReportLabel(_ id: UUID) -> String? {
        ExtraRequestHistory(self)[id]?.label
    }
}

/// Reverse a bounded slice, not the entire underlying history. Positions
/// are always relative to the original chronological record.
public struct ReportWindow: Sendable, Equatable {
    public static let size = 8
    public let page: Int
    public let pages: Int
    public let range: Range<Int>

    public init(count: Int, page requested: Int = 0) {
        let n = max(0, count)
        pages = n == 0 ? 0 : 1 + (n - 1) / Self.size
        page = max(0, min(pages - 1, requested))
        let end = n - page * Self.size
        range = max(0, end - Self.size)..<end
    }

    public static func page(for index: Int, count: Int) -> Int? {
        guard index >= 0, index < count else { return nil }
        return (count - 1 - index) / size
    }
}

extension ReleaseReview {
    public var latestCorrectionPage: Int? {
        guard let index = contacts.lastIndex(where: { $0.value.contact.kind == .correction }) else { return nil }
        return ReportWindow.page(for: index, count: contacts.count)
    }
}
