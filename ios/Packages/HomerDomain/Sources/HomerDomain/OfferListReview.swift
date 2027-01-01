import Foundation
import HomerContracts

/// Edits live here until applied to the form. Applying and saving are
/// separate decisions. Neither one edits a household quantity.
public struct OfferListReview: Sendable {
    public enum Kind: Sendable { case paste, printed, pdf }
    public let rows: [OfferRow]
    public let targets: [OfferListTarget]
    public private(set) var links: [Int: String]
    public private(set) var omissions = Set<String>()
    public var approved = false
    public var combined = false
    public let kind: Kind
    private let reasons: [Int: OfferRowNote]
    private let snapshot: OfferListVersion?
    private let source: String?
    private let basis: MoveScopeRecordedBoxBasis?
    private let planned: String?

    public init(_ input: String, draft: OfferScopeDraft) throws {
        self.init(rows: try OfferRows.parse(input), targets: draft.listTargets, draft: draft, source: input)
    }
    public init(printed draft: OfferScopeDraft) throws {
        guard let original = draft.originalList, !original.verified.isEmpty else { throw OfferRowError(.empty) }
        let rows = try original.verified.map { row in
            guard let line = CountLine.read(row.span.quote) else { throw OfferRowError(.stale) }
            return OfferRow(id: row.index + 1, line: 0, page: row.span.page, text: row.span.quote, parsed: line)
        }
        self.init(rows: rows, targets: draft.listTargets, draft: draft, kind: .printed)
    }
    public init(pdf: DocumentText, original: OfferListSource, draft: OfferScopeDraft) throws {
        guard draft.originalList == original, pdf.pageCount == original.pageCount else { throw OfferRowError(.stale) }
        let rows = try OfferRows.pdf(pdf)
        guard !rows.isEmpty else { throw OfferRowError(.empty) }
        self.init(rows: rows, targets: draft.listTargets, draft: draft, kind: .pdf)
    }
    init(
        rows: [OfferRow], targets: [OfferListTarget], draft: OfferScopeDraft? = nil, source: String? = nil,
        kind: Kind = .paste
    ) {
        self.rows = rows
        self.targets = targets
        self.kind = kind
        self.source = source
        snapshot = draft?.version
        basis = draft?.basis
        planned = draft?.planned
        let usable = rows.filter { $0.issue == nil }
        let home = targets.filter { !$0.isCartonTotal }
        let carton = targets.first(where: \.isCartonTotal)
        let cartonPieces = home.contains(where: { CountLine.carton($0.label) })
        let cartonRows = usable.filter { $0.carton != nil }.count
        let printed = Dictionary(grouping: usable) { CountLine.key($0.label ?? "") }
        let byName = Dictionary(grouping: home) { CountLine.key($0.label) }
        var links = [Int: String]()
        var reasons = [Int: OfferRowNote]()
        func room(_ value: String) -> String { CountLine.compact(value).lowercased() }
        func match(_ row: OfferRow) -> OfferRowNote? {
            if let issue = row.issue { return issue }
            guard let label = row.label else { return .read }
            let target: OfferListTarget
            if let part = row.carton {
                if part == .part || !row.room.isEmpty { return .part }
                if cartonRows != 1 { return .cartons }
                if cartonPieces { return .repeated }
                guard let carton else { return .unknown }
                target = carton
            } else {
                let key = CountLine.key(label)
                guard let names = byName[key] else { return .unknown }
                let place = room(row.room)
                let choices = place.isEmpty ? names : names.filter { room($0.room) == place }
                guard choices.count == 1, let piece = choices.first else { return .room }
                if printed[key]?.contains(where: {
                    $0.id != row.id && (place.isEmpty || $0.room.isEmpty || place == room($0.room))
                }) == true {
                    return .repeated
                }
                target = piece
            }
            guard target.available else { return .filled }
            links[row.id] = target.id
            return nil
        }
        for row in rows { reasons[row.id] = match(row) }
        self.links = links
        self.reasons = reasons
    }
    public var summary: OfferListSummary { .init(self) }
    public func reason(_ row: OfferRow) -> OfferRowNote { reasons[row.id] ?? .skipped }
    public func choices(for row: OfferRow) -> [OfferListTarget] {
        guard row.issue == nil, let count = row.count else { return [] }
        var taken = Set(links.values)
        if let own = links[row.id] { taken.remove(own) }
        return targets.filter { t in
            t.available && !omissions.contains(t.id)
                && (t.isCartonTotal ? row.carton != nil : count <= 10000 && !taken.contains(t.id))
        }
    }
    public mutating func connect(_ rowID: Int, to id: String?) throws {
        guard let row = rows.first(where: { $0.id == rowID }), row.issue == nil else { throw OfferRowError(.stale) }
        if let id, !choices(for: row).contains(where: { $0.id == id }) { throw OfferRowError(.occupied) }
        links[rowID] = id
        approved = false
        combined = false
    }
    public mutating func omit(_ id: String) throws {
        guard let t = targets.first(where: { $0.id == id }), !t.isCartonTotal, t.available, !links.values.contains(id)
        else { throw OfferRowError(.occupied) }
        if !omissions.insert(id).inserted { omissions.remove(id) }
        approved = false
        combined = false
    }

    func matches(_ draft: OfferScopeDraft) -> Bool {
        draft.version == snapshot && draft.listTargets == targets && draft.basis == basis && draft.planned == planned
    }
    func checkedChanges() throws -> [OfferListChange] {
        let overview = summary
        guard !overview.changes.isEmpty else { throw OfferRowError(.choose) }
        guard overview.changes.allSatisfy({ (0...($0.target.isCartonTotal ? 100_000 : 10_000)).contains($0.quantity) })
        else {
            throw OfferRowError(.range)
        }
        guard overview.cartonLines <= 1 || combined else { throw OfferRowError(.combined) }
        guard approved else { throw OfferRowError(.consent) }
        return overview.changes
    }
    public func applying(to draft: OfferScopeDraft, source input: String, board: MoveBoard) throws -> OfferScopeDraft {
        guard draft.isCurrent(board), matches(draft),
            kind != .paste || source?.utf8.elementsEqual(input.utf8) == true
        else { throw OfferRowError(.stale) }
        var copy = draft
        for change in try checkedChanges() {
            if let item = change.target.itemID {
                copy.counts[item] = String(change.quantity)
            } else if change.target.isCartonTotal {
                copy.quotedBoxes = String(change.quantity)
            } else {
                throw OfferRowError(.stale)
            }
        }
        return copy
    }
}
