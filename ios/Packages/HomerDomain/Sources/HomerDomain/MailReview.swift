import Foundation
import HomerContracts

public enum MailSection: String, CaseIterable, Identifiable, Hashable, Sendable {
    case post, senders, records
    public var id: String { rawValue }
    public var label: MailWords.Phrase {
        switch self {
        case .post: .post
        case .senders: .senders
        case .records: .records
        }
    }
    public var check: MailWords.Phrase {
        switch self {
        case .post: .postCheck
        case .senders: .sendersCheck
        case .records: .recordsCheck
        }
    }
    public var next: MailSection? {
        switch self {
        case .post: .senders
        case .senders: .records
        case .records: nil
        }
    }
    public var action: MailWords.Phrase {
        switch self {
        case .post: .nextSenders
        case .senders: .nextRecords
        case .records: .close
        }
    }
    var step: MailReviewStep { .init(rawValue: rawValue) }
}

public enum MailQuestion: String, CaseIterable, Identifiable, Hashable, Sendable {
    public typealias Word = MailWords.Phrase
    case household, duration, licensing
    public var id: String { rawValue }
    public var section: MailSection { self == .licensing ? .records : .post }
    public var title: Word {
        switch self {
        case .household: .household
        case .duration: .duration
        case .licensing: .licensing
        }
    }
    private var options: [(Word, Word)] {
        switch self {
        case .household:
            [
                (.single, .onePerson), (.family, .allTogether), (.stay, .staysBehind), (.different, .differentNames),
                (.apart, .moreThanOne), (.agent, .onBehalf), (.other, .specialOrder),
            ]
        case .duration:
            [(.permanent, .permanentPlan), (.temporary, .temporaryPlan), (.short, .askPost), (.abroad, .goingAbroad)]
        case .licensing:
            [(.current, .waExisting), (.arriving, .waArriving), (.other, .waOther)]
        }
    }
    public var answers: [Word] { options.map(\.0) }
    public func advice(_ selected: Word?) -> Word? { options.first(where: { $0.0 == selected })?.1 }
    public func references(_ selected: Word?) -> [Word] {
        guard self == .licensing else { return [] }
        switch selected {
        case .current: return [.licenseSite, .carSite]
        case .arriving: return [.arrivingSite, .carSite]
        default: return []
        }
    }
}

public enum MailHelp: String, CaseIterable, Identifiable, Hashable, Sendable {
    case concern, safety
    public var id: String { rawValue }
    public var title: MailWords.Phrase { self == .concern ? .concern : .safety }
}

/// Immutable, reviewed values for the single commit. Cannot contain a sender,
/// authority, household description, help request or other session response.
public struct MailSave: Sendable {
    let reminder: MailReminder
    let steps: [MailReviewStep]
    fileprivate init(reminder: MailReminder, steps: [MailReviewStep]) {
        self.reminder = reminder
        self.steps = steps
    }
    func payload(in board: MoveBoard) throws -> MoveMailReviewed {
        let current = MailReminder(board)
        guard board.stage != .closed, current == reminder, !current.manual,
            current.steps != steps || current.competing
        else { throw MailError.stale }
        return try current.record(whole: false, steps: steps)
    }
}

public struct MailReview: Sendable {
    public typealias Word = MailWords.Phrase
    public let reminder: MailReminder?
    public let mode: Word
    public var spanish: Bool
    public var words: MailWords { MailWords(spanish: spanish) }
    public private(set) var section: MailSection
    public private(set) var help: MailHelp?
    public private(set) var marked: Set<MailSection>
    public private(set) var checked: Set<Word> = []
    public private(set) var answers: [MailQuestion: Word] = [:]
    public private(set) var keepEmpty = false

    public init(_ board: MoveBoard? = nil, spanish: Bool = false) {
        let current = board.map(MailReminder.init)
        self.spanish = spanish
        reminder = current
        if board == nil {
            mode = .temporaryOnly
        } else if board?.stage == .closed {
            mode = .closed
        } else if current?.incomplete == true {
            mode = .incomplete
        } else if current?.manual == true {
            mode = .manual
        } else {
            mode = .saving
        }
        let selected = Set(MailSection.allCases.filter { current?.steps.contains($0.step) == true })
        marked = selected
        section = MailSection.allCases.first(where: { !selected.contains($0) }) ?? .post
    }
    public var editable: Bool { mode == .saving }
    public var canMark: Bool { editable || mode == .temporaryOnly }
    public var resolving: Bool { editable && reminder?.competing == true }
    public var title: Word { help?.title ?? .title }
    var ordered: [MailReviewStep] { MailSection.allCases.filter { marked.contains($0) }.map(\.step) }
    public var changed: Bool { editable && (keepEmpty || ordered != reminder?.steps) }
    public var canSave: Bool { help == nil && changed }
    public var saveLabel: Word {
        if resolving { return .reconcile }
        if marked.isEmpty && reminder?.steps.isEmpty == false { return .reset }
        return marked.count == 3 ? .complete : .save
    }
    public var progress: String {
        "\(words(changed ? .change : .saved)) · \(marked.count)/3"
    }
    public var stateLinks: [Word] { MailQuestion.licensing.references(answers[.licensing]) }
    public func description(_ version: MailReminder.Version) -> String {
        if version.whole { return words(.manualVersion) }
        if version.steps.isEmpty { return words(.noneReviewed) }
        return MailSection.allCases.filter { version.steps.contains($0.step) }.map { words($0.label) }.joined(
            separator: " · ")
    }
    public mutating func visit(_ next: MailSection) {
        guard help == nil else { return }
        section = next
    }
    public mutating func showHelp(_ choice: MailHelp?) { help = choice }
    public mutating func answer(_ key: MailQuestion, _ value: Word?) {
        guard help == nil, section == key.section, value == nil || key.advice(value) != nil else { return }
        answers[key] = value
    }
    public mutating func tick(_ key: Word, _ on: Bool) {
        guard help == nil, section == .senders, MailWords.senders.contains(key) else { return }
        if on { checked.insert(key) } else { checked.remove(key) }
    }
    public mutating func mark(_ key: MailSection, _ on: Bool) {
        guard help == nil, key == section, canMark else { return }
        if on { marked.insert(key) } else { marked.remove(key) }
        keepEmpty = false
    }
    public mutating func resolveWithNoSteps(_ on: Bool) {
        guard help == nil, resolving, marked.isEmpty else { return }
        keepEmpty = on
    }
    public func request() throws -> MailSave {
        guard let reminder, canSave else { throw MailError.stale }
        return .init(reminder: reminder, steps: ordered)
    }
}
