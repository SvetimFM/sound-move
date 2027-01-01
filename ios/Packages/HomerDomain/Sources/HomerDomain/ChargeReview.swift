import Foundation
import HomerContracts

public struct ChargeRead: Sendable, Identifiable {
    public let id = UUID()
    fileprivate let text: String
    public struct Response: Sendable {
        fileprivate let id: UUID
        fileprivate let result: Result<ChargeSheet, ChargeIssue>
    }
    @concurrent public func run() async -> Response {
        Response(id: id, result: parse())
    }
    private func parse() -> Result<ChargeSheet, ChargeIssue> {
        if Task.isCancelled { return .failure(.init(.changed)) }
        do {
            return .success(try ChargeSheet.read(text))
        } catch { return .failure(error as? ChargeIssue ?? .init(.unclear)) }
    }
}

public struct ChargePage: Sendable {
    public struct Row: Identifiable, Sendable {
        public let line: ChargeLine
        public let position: Int
        public let repeated: Bool
        public let competing: Bool
        public var id: UUID { line.id }
    }
    public static let size = 8
    public let rows: [Row]
    public let index: Int
    public let count: Int
    public let available: Int
    public let focused: Bool
    public var hasNext: Bool { index + 1 < count }
    public var hasPrevious: Bool { index > 0 }

    fileprivate init(sheet: ChargeSheet, index: Int, focused: Bool) {
        let audit = sheet.audit
        let useFilter = focused && !audit.flagged.isEmpty
        let indices = sheet.lines.indices.filter { !useFilter || audit.flagged.contains(sheet.lines[$0].id) }
        let total = max(1, (indices.count + Self.size - 1) / Self.size)
        let current = max(0, min(total - 1, index))
        self.index = current
        self.count = total
        self.available = indices.count
        self.focused = useFilter
        rows = indices.dropFirst(current * Self.size).prefix(Self.size).map { i in
            let line = sheet.lines[i]
            return Row(
                line: line, position: i + 1, repeated: audit.repeated.contains(line.id),
                competing: audit.competing.contains(line.id))
        }
    }
}

/// Editing only changes this local session. Every confirmed price belongs
/// to one revision. Neither a paste nor a confirmed list updates a move.
public struct ChargeReview: Sendable {
    public typealias Word = ChargeWords.Phrase
    public enum Screen: Equatable, Sendable { case start, lines, edit, result }
    public enum Decision: Equatable, Sendable {
        case close, manual, cancelEdit, startOver
        case remove(UUID, UUID)
        public var question: Word {
            switch self {
            case .close: .discard
            case .manual: .discardPaste
            case .cancelEdit: .discardEdit
            case .startOver: .reset
            case .remove: .confirmRemoval
            }
        }
        public var confirm: Word {
            switch self {
            case .close: .dismissed
            case .manual: .chooseHand
            case .cancelEdit: .leaveEditor
            case .startOver: .startOver
            case .remove: .remove
            }
        }
    }

    public var spanish: Bool
    public var words: ChargeWords { ChargeWords(spanish: spanish) }
    public private(set) var paste = ""
    public private(set) var screen = Screen.start
    public private(set) var sheet = ChargeSheet()
    public private(set) var edit: ChargeEdit?
    public private(set) var reviewed = false
    public private(set) var repeats = false
    public private(set) var result: ChargeComparison?
    public private(set) var reading: ChargeRead?
    public private(set) var issue: Word?
    public private(set) var decision: Decision?
    public private(set) var finished = false
    /// Position to read after an edit, even when resolving the last flagged
    /// item has switched the list back to hundreds of unfiltered rows.
    public private(set) var selection: UUID?
    private var index = 0
    private var filter = false
    public var page: ChargePage { .init(sheet: sheet, index: index, focused: filter) }
    public var hasDraft: Bool {
        !paste.isEmpty || (!sheet.example && (!sheet.lines.isEmpty || edit?.changed == true))
    }
    public var canRead: Bool {
        screen == .start && ready && !paste.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var ready: Bool { !finished && reading == nil && decision == nil }
    public var title: Word {
        switch screen {
        case .start: .title
        case .lines: .review
        case .edit: edit?.original == nil ? .add : .edit
        case .result: .result
        }
    }
    public var canCompare: Bool {
        let audit = sheet.audit
        return screen == .lines && ready && !audit.empty && audit.unresolved.isEmpty && reviewed
            && (audit.repeated.isEmpty || repeats)
    }
    public init(spanish: Bool = false) { self.spanish = spanish }
    public mutating func typePaste(_ value: String) {
        guard screen == .start && ready else { return }
        issue = nil
        paste = value
    }

    public mutating func beginReading() {
        guard ready, screen == .start else { return }
        guard canRead else {
            issue = .empty
            return
        }
        guard paste.utf8.prefix(200_001).count <= 200_000 else {
            issue = .tooLong
            return
        }
        issue = nil
        reading = ChargeRead(text: paste)
    }

    public mutating func finishReading(_ response: ChargeRead.Response) {
        guard !finished, screen == .start, response.id == reading?.id else { return }
        reading = nil
        switch response.result {
        case .failure(let error): issue = error.message
        case .success(let parsed):
            // Never turn a demonstration into a real price list.
            guard !parsed.example && !parsed.lines.isEmpty else {
                issue = .changed
                return
            }
            paste = ""
            replace(parsed)
        }
    }

    public mutating func practice() {
        guard ready, screen == .start else { return }
        do { replace(try ChargeSheet.practice(spanish: spanish)) } catch { issue = .unclear }
    }
    public mutating func leavePractice() {
        guard ready, sheet.example else { return }
        let preserved = paste
        self = Self(spanish: spanish)
        paste = preserved
    }

    public mutating func ask(_ action: Decision) {
        guard decision == nil, !finished else { return }
        if reading != nil {
            guard action == .close else { return }
            reading = nil
        }
        let prompt: Bool
        switch action {
        case .close: prompt = hasDraft
        case .manual:
            guard screen == .start else { return }
            prompt = !paste.isEmpty
        case .cancelEdit:
            guard let edit, screen == .edit else { return }
            prompt = edit.changed
        case .startOver:
            guard screen == .lines || screen == .result, !sheet.example else { return }
            prompt = !sheet.lines.isEmpty
        case .remove(let id, let revision):
            guard screen == .lines, sheet.revision == revision,
                sheet.lines.contains(where: { $0.id == id && $0.source == nil })
            else { return }
            prompt = true
        }
        decision = action
        if !prompt { resolve(action, proceed: true) }
    }

    public mutating func resolve(_ action: Decision, proceed: Bool) {
        guard decision == action else { return }
        decision = nil
        if !proceed { return }
        switch action {
        case .close:
            self = Self(spanish: spanish)
            finished = true
        case .manual:
            paste = ""
            replace(.init())
            beginEdit(nil, revision: sheet.revision)
        case .cancelEdit:
            selection = edit?.original?.id
            edit = nil
            issue = nil
            screen = sheet.lines.isEmpty ? .start : .lines
        case .startOver:
            self = Self(spanish: spanish)
        case .remove(let id, let revision):
            changeInclusion(id, revision: revision, include: false)
        }
    }

    public mutating func changePage(_ offset: Int) {
        guard ready, screen == .lines, offset == 1 || offset == -1 else { return }
        index = max(0, min(page.count - 1, index + offset))
    }
    public mutating func toggleFlagged() {
        guard ready, screen == .lines, !sheet.audit.flagged.isEmpty else { return }
        index = 0
        filter.toggle()
    }

    public mutating func beginEdit(_ id: UUID?, revision: UUID) {
        guard ready, screen == .lines else { return }
        guard revision == sheet.revision else {
            issue = .changed
            return
        }
        do {
            edit = try id.map { try sheet.editing($0) } ?? sheet.adding()
            issue = nil
            screen = .edit
        } catch { issue = .changed }
    }
    public mutating func update(_ id: UUID, _ adjustment: (inout ChargeEdit) -> Void) {
        guard ready, screen == .edit, var draft = edit, draft.id == id else { return }
        adjustment(&draft)
        guard draft.id == id else { return }
        edit = draft
        issue = nil
    }
    public mutating func keepEdit(_ id: UUID) {
        guard ready, screen == .edit, let edit, edit.id == id else { return }
        do {
            let corrected = try sheet.applying(edit)
            if edit.original == nil { filter = false }
            replace(corrected, returningTo: edit.original?.id ?? corrected.lines.last?.id)
        } catch { issue = (error as? ChargeIssue)?.message ?? .changed }
    }

    public mutating func exclude(_ id: UUID, revision: UUID) {
        guard ready, screen == .lines else { return }
        guard revision == sheet.revision, let row = sheet.lines.first(where: { $0.id == id }) else {
            issue = .changed
            return
        }
        if row.source == nil {
            ask(.remove(id, revision))
        } else {
            changeInclusion(id, revision: revision, include: false)
        }
    }
    public mutating func restore(_ id: UUID, revision: UUID) {
        guard ready, screen == .lines else { return }
        changeInclusion(id, revision: revision, include: true)
    }

    private mutating func changeInclusion(_ id: UUID, revision: UUID, include: Bool) {
        do {
            let next = try sheet.changingInclusion(id, revision: revision, include: include)
            // After removing a manual entry, pick the closest surviving neighbor.
            let old = sheet.lines.firstIndex(where: { $0.id == id }) ?? 0
            let nearby = next.lines.isEmpty ? nil : next.lines[min(old, next.lines.count - 1)].id
            replace(next, returningTo: nearby)
        } catch {
            issue = (error as? ChargeIssue)?.message ?? .changed
        }
    }

    private mutating func replace(_ next: ChargeSheet, returningTo id: UUID? = nil) {
        sheet = next
        edit = nil
        issue = nil
        result = nil
        reviewed = false
        repeats = false
        screen = .lines
        let current = page
        index = current.index
        filter = current.focused
        selection = nil
        if let id {
            if filter {
                selection = current.rows.first(where: { $0.id == id })?.id ?? current.rows.first?.id
            } else if let row = sheet.lines.firstIndex(where: { $0.id == id }) {
                index = row / ChargePage.size
                selection = id
            }
        }
    }

    public mutating func check(_ on: Bool, revision: UUID, duplicate: Bool = false) {
        guard ready, screen == .lines, revision == sheet.revision else { return }
        if duplicate {
            guard !sheet.audit.repeated.isEmpty else { return }
            repeats = on
        } else {
            guard sheet.audit.unresolved.isEmpty, !sheet.audit.empty else { return }
            reviewed = on
        }
        issue = nil
    }

    public mutating func compare(_ revision: UUID) {
        guard ready, screen == .lines else { return }
        do {
            result = try sheet.compare(revision: revision, reviewed: reviewed, repeats: repeats)
            issue = nil
            screen = .result
        } catch { issue = (error as? ChargeIssue)?.message ?? .changed }
    }
    public mutating func revisit() {
        guard ready, screen == .result else { return }
        screen = .lines
        result = nil
        reviewed = false
        repeats = false
    }
}
