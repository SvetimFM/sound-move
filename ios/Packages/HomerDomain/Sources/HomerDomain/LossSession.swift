import Foundation
import HomerContracts

/// A four-step flow plus two small editors within the property step.
/// An observation can invalidate a session even if SwiftUI has not yet
/// dismissed a child presentation.
public struct LossSession: Sendable {
    public enum Step: Hashable, Sendable {
        case guide, shipment, property, line, evidence, preview, stale
        public var title: LossWords.Key {
            switch self {
            case .guide: .guide
            case .shipment: .shipment
            case .property: .property
            case .line: .claimLine
            case .evidence: .optionalProof
            case .preview: .preview
            case .stale: .letterTitle
            }
        }
        public var number: Int {
            switch self {
            case .guide: 1
            case .shipment: 2
            case .property, .line, .evidence: 3
            case .preview: 4
            case .stale: 0
            }
        }
    }
    public private(set) var letter: LossLetter
    public private(set) var step = Step.guide
    public private(set) var editing: LossLine?
    public private(set) var consent: LossConsent?
    public private(set) var pending = false
    public private(set) var day: CalendarDate
    public let preferred: UUID?
    private var original: LossLine?
    public var words: LossWords { letter.words }
    public var dirtyLine: Bool { editing != original }
    public var updating: Bool {
        guard let editing else { return false }
        return letter.lines.contains { $0.id == editing.id }
    }
    public init(
        in board: MoveBoard?, spanish: Bool = false, preferred: UUID? = nil, practice: Bool = false,
        day: CalendarDate = .civil(Date())
    ) {
        letter = LossLetter(in: board, spanish: spanish, practice: practice, day: day)
        self.preferred = preferred
        self.day = day
    }
    public mutating func observe(_ board: MoveBoard?, owner: UUID?) {
        guard step != .stale else { return }
        guard owner == letter.householdID, letter.current(in: board) else {
            consent = nil
            editing = nil
            original = nil
            letter = LossLetter(spanish: letter.spanish, practice: letter.practice, day: day)
            step = .stale
            pending = false
            return
        }
    }
    public mutating func choose(_ service: LossService) {
        guard step == .guide, letter.service != service else { return }
        letter.service = service
        pending = true
    }
    public mutating func date(_ value: CalendarDate) {
        guard step == .shipment, day != value else { return }
        day = value
        letter.date = LossField.day(day)
        pending = true
    }
    public func value(_ key: LossWords.Key) -> String {
        switch key {
        case .to: letter.to
        case .from: letter.from
        case .reference: letter.reference
        case .piece: editing?.piece ?? ""
        case .detail: editing?.detail ?? ""
        case .money: editing?.money ?? ""
        case .missing: editing?.missing ?? ""
        case .damaged: editing?.damaged ?? ""
        default: ""
        }
    }
    public mutating func write(_ key: LossWords.Key, _ text: String) {
        guard value(key) != text else { return }
        switch (step, key) {
        case (.shipment, .to): letter.to = text
        case (.shipment, .from): letter.from = text
        case (.shipment, .reference): letter.reference = text
        case (.line, .piece): editing?.piece = text
        case (.line, .detail): editing?.detail = text
        case (.line, .money): editing?.money = text
        case (.line, .missing) where editing?.sourceID == nil: editing?.missing = text
        case (.line, .damaged) where editing?.sourceID == nil: editing?.damaged = text
        default: return
        }
        if step != .line { pending = true }
    }
    public mutating func include(_ source: UUID? = nil) throws(LossProblem) {
        guard step == .property else { throw .init(.stale) }
        editing = try letter.begin(source)
        original = editing
        step = .line
    }
    public mutating func edit(_ id: UUID) throws(LossProblem) {
        guard step == .property, let row = letter.lines.first(where: { $0.id == id }) else { throw .init(.stale) }
        editing = row
        original = row
        step = .line
    }
    public mutating func remove(_ id: UUID) {
        guard step == .property else { return }
        letter.remove(id)
    }
    public mutating func evidence() {
        guard step == .property, !letter.lines.isEmpty, letter.moveID != nil else { return }
        step = .evidence
    }
    public mutating func select(_ evidence: LossSelection) throws(LossProblem) {
        guard step == .evidence else { throw .init(.stale) }
        _ = try letter.choices.selected(evidence)
        letter.evidence = evidence
    }
    public mutating func clearEvidence() {
        guard step == .evidence || step == .property else { return }
        letter.evidence = .init()
    }
    public mutating func back() {
        switch step {
        case .guide, .stale: return
        case .shipment: step = .guide
        case .line:
            editing = nil
            original = nil
            step = .property
        case .property: step = .shipment
        case .evidence: step = .property
        case .preview:
            consent = nil
            step = .property
        }
    }
    public mutating func advance(in board: MoveBoard?) throws(LossProblem) {
        guard letter.current(in: board) else { throw .init(.stale) }
        switch step {
        case .guide:
            guard letter.service != nil else { throw .init(.badService, .service) }
            step = .shipment
        case .shipment:
            if let problem = letter.headerProblem { throw problem }
            step = .property
        case .line:
            guard let editing else { throw .init(.stale) }
            try letter.keep(editing)
            pending = true
            back()
        case .evidence: back()
        case .property:
            consent = .init(try letter.review(in: board))
            step = .preview
        case .preview, .stale: throw .init(.stale)
        }
    }
    public mutating func language(in board: MoveBoard?) throws(LossProblem) {
        guard step != .stale, letter.current(in: board) else { throw .init(.stale) }
        let review = step == .preview
        if review { back() }
        letter.spanish.toggle()
        if review { try advance(in: board) }
    }
    public func checked(_ key: LossWords.Key) -> Bool {
        guard let consent else { return false }
        switch key {
        case .intent: return consent.intent
        case .privateCopy: return consent.privateCopy
        case .carrierCheck: return consent.carrierCheck
        default: return false
        }
    }
    public mutating func confirm(_ key: LossWords.Key, _ on: Bool) {
        guard step == .preview else { return }
        switch key {
        case .intent: consent?.intent = on
        case .privateCopy: consent?.privateCopy = on
        case .carrierCheck: consent?.carrierCheck = on
        default: return
        }
    }
    public func approved(in board: MoveBoard?, owner: UUID?) throws(LossProblem) -> LossCopy {
        guard step == .preview, let consent else { throw .init(.reviewFirst) }
        guard owner == letter.householdID else { throw .init(.stale) }
        return try consent.approved(letter, in: board)
    }
}
