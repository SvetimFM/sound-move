import Foundation

/// A temporary rental statement. Only reviewed text can be handed to
/// a share control. No move, household reference or storage is accepted.
public struct DepositSession: Sendable {
    public typealias Word = DepositReview.Word
    public enum Stage: Hashable, Sendable { case form, review, letter }
    public enum Action: Sendable, Equatable {
        case choose(Word, Word)
        case money(Word, String)
        case reason(UUID, Word)
        case value(UUID, String)
        case complete(Bool)
        case add
        case remove(UUID)
        case review, prepare, back
        case include(Bool)
        case language, clear, close
    }
    public struct Confirmation: Sendable, Equatable, Identifiable {
        public let id = UUID()
        fileprivate let action: Action
        public var prompt: Word {
            if case .remove = action { return .removeConfirm }
            return .discard
        }
        public var confirm: Word {
            if case .remove = action { return .removeRow }
            return .discardAction
        }
    }
    public struct Focus: Sendable, Equatable {
        public let id = UUID()
        public let field: String
    }

    public private(set) var spanish: Bool
    public private(set) var answers = DepositReview()
    public private(set) var stage: Stage = .form
    public private(set) var decision: Confirmation?
    public private(set) var focus = Focus(field: "title")
    public private(set) var page = UUID()
    public private(set) var finished = false
    public private(set) var checking = false
    public private(set) var include = false
    public private(set) var result: DepositReview.Analysis

    public init(spanish: Bool = false) {
        self.spanish = spanish
        result = answers.analyze()
    }
    public var words: DepositWords { DepositWords(spanish: spanish) }
    public var changed: Bool { answers.dirty || answers.kind != .unsure || answers.place != .elsewhere }
    public var title: Word {
        switch stage {
        case .form: .title
        case .review: .reviewTitle
        case .letter: .askTitle
        }
    }
    public var draft: String? {
        guard stage == .letter, !finished, decision == nil else { return nil }
        return result.report?.request(words, include: include)
    }
    public func error(_ key: String) -> Word? {
        stage == .form && checking ? result.error(for: key) : nil
    }

    // A menu, amount editor, consent or deletion from a previous screen
    // can’t act on a fresh request even if a row has the same index.
    public mutating func apply(_ action: Action, from token: UUID) {
        guard token == page, !finished, decision == nil else { return }
        switch action {
        case .close, .clear:
            if changed { decision = Confirmation(action: action) } else { discard(action) }
        case .language:
            spanish.toggle()
            include = false
            page = UUID()
        case .back:
            guard stage != .form else { return }
            open(stage == .letter ? .review : .form)
        case .prepare:
            guard stage == .review, result.report != nil else { return }
            open(.letter)
        case .include(let agree):
            guard stage == .letter, result.report?.amounts.isEmpty == false else { return }
            include = agree
            page = UUID()
        case .review:
            guard stage == .form else { return }
            if let error = result.errors.first {
                checking = true
                focus = Focus(field: error.field)
            } else if result.report != nil {
                open(.review)
            }
        case .add:
            guard stage == .form, answers.itemized, answers.lines.count < DepositReview.maximum else { return }
            answers.lines.append(.init())
            updated(replaceControls: true)
            focus = Focus(field: "kind-\(answers.lines.count-1)")
        case .remove(let id):
            guard stage == .form, answers.itemized, let row = answers.lines.first(where: { $0.id == id }) else {
                return
            }
            if row.kind == .rowChoose && row.value.isEmpty {
                discard(action)
            } else {
                decision = Confirmation(action: action)
            }
        case .complete(let checked):
            guard stage == .form, answers.itemized else { return }
            answers.complete = checked
            result = answers.analyze()
        case .choose(let key, let value):
            guard stage == .form else { return }
            switch key {
            case .place where DepositWords.places.contains(value): answers.place = value
            case .kind where DepositWords.kinds.contains(value): answers.kind = value
            case .statement where answers.kind == .refundable && DepositWords.statements.contains(value):
                answers.statement = value
            case .returned where answers.kind == .refundable && DepositWords.returns.contains(value):
                answers.returned = value
            case .checklist where answers.kind == .refundable && DepositWords.checks.contains(value):
                answers.checklist = value
            default: return
            }
            updated(replaceControls: true)
        case .money(let key, let value):
            guard stage == .form, answers.kind == .refundable else { return }
            switch key {
            case .paid: answers.paid = value
            case .refundPrinted where answers.paperKnown: answers.written = value
            case .refundReceived where answers.returned == .received: answers.amount = value
            default: return
            }
            updated()
        case .value(let id, let value):
            guard stage == .form, answers.itemized, let i = answers.lines.firstIndex(where: { $0.id == id }) else {
                return
            }
            answers.lines[i].value = value
            updated()
        case .reason(let id, let value):
            guard stage == .form, answers.itemized, DepositWords.charges.contains(value),
                let i = answers.lines.firstIndex(where: { $0.id == id })
            else { return }
            answers.lines[i].kind = value
            updated(replaceControls: true)
        }
    }

    public mutating func resolve(_ confirmation: Confirmation, discarding: Bool) {
        guard decision == confirmation, !finished else { return }
        decision = nil
        page = UUID()
        if discarding { discard(confirmation.action) }
    }

    private mutating func updated(replaceControls: Bool = false) {
        answers.complete = false
        include = false
        result = answers.analyze()
        if replaceControls { page = UUID() }
    }

    private mutating func open(_ next: Stage) {
        stage = next
        checking = false
        include = false
        focus = Focus(field: "title")
        page = UUID()
    }

    private mutating func discard(_ action: Action) {
        switch action {
        case .remove(let id):
            guard let i = answers.lines.firstIndex(where: { $0.id == id }) else { return }
            answers.lines.remove(at: i)
            updated(replaceControls: true)
            focus = Focus(field: answers.lines.isEmpty ? "lines" : "kind-\(min(i,answers.lines.count-1))")
        case .clear, .close:
            self = Self(spanish: spanish)
            finished = action == .close
        default: break
        }
    }
}
