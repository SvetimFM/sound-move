import Foundation

/// A temporary calculation. Views render the step, then return only the
/// current action. Pasted source material is never held in this session.
public struct WeightSession: Sendable {
    public enum Step: Sendable { case guide, readings, lines, result, question, note, saved, stale }
    public private(set) var step: Step = .guide
    public private(set) var spanish: Bool
    public private(set) var guide = WeightGuidance()
    public private(set) var values: [WeightField: String] = [:]
    public private(set) var second = false
    public private(set) var confirmed = false
    public private(set) var candidates: [WeightField: Int] = [:]
    public private(set) var chosen = Set<WeightField>()
    public private(set) var target: WeightTicket?
    public private(set) var revision = UUID()
    public private(set) var result: WeightComparison?
    public private(set) var include = false
    private var permission: String?
    private var basis: WeightBasis?
    private var noteID = UUID()

    public init(in board: MoveBoard? = nil, request: UUID? = nil, spanish: Bool = false) {
        self.spanish = spanish
        basis = board.flatMap { WeightBasis($0, request: request) }
        if (board != nil || request != nil) && basis == nil { step = .stale }
    }
    public var owner: UUID? { basis?.move.householdId }
    public var moveID: UUID? { basis?.move.id }
    public var words: WeightWords { .init(spanish: spanish) }
    public var sources: [WeightField: Int] { basis?.sources ?? [:] }
    public var noPounds: Bool { basis?.noPounds == true }
    public var canKeep: Bool { basis != nil && result != nil }
    public var changed: Bool { !values.isEmpty || !candidates.isEmpty }
    private var reweighed: Bool { second && WeightTicket.second.fields.contains { values[$0] != nil } }
    public var prompt: WeightPrompt { guide.prompt(reweighed: reweighed) }
    public var consent: WeightWords.Key {
        if step == .note { return .saveCheck }
        return prompt == .demand ? .confirmDemand : .privateCopy
    }
    public var procedure: WeightWords.Key? { guide.procedure(reweighed: reweighed) }
    public var preview: String? {
        switch step {
        case .question:
            return guide.question(words, result: result, include: include, noPounds: noPounds, reweighed: reweighed)
        case .note: return result?.note(words)
        default: return nil
        }
    }
    public var approved: Bool { permission != nil && permission == preview }
    public var title: WeightWords.Key {
        switch step {
        case .guide, .stale: .heading
        case .readings: .enter
        case .lines: .reviewLines
        case .result: .result
        case .question: .question
        case .note: .reviewNote
        case .saved: .saved
        }
    }

    private mutating func go(_ step: Step) {
        self.step = step
        permission = nil
        include = false
        revision = UUID()
        if step != .lines {
            target = nil
            candidates = [:]
            chosen = []
        }
        if step == .guide || step == .readings {
            result = nil
            confirmed = false
        }
    }
    public mutating func back() {
        switch step {
        case .question: go(result == nil ? .guide : .result)
        case .note: go(.result)
        case .result, .lines: go(.readings)
        case .readings: go(.guide)
        default: break
        }
    }
    public mutating func setLanguage() {
        spanish.toggle()
        permission = nil
        revision = UUID()
        if step == .lines { chosen = [] }
    }
    public mutating func choose(_ trip: WeightTrip) { if step == .guide { guide.choose(trip) } }
    public mutating func choose(_ method: WeightMethod) { if step == .guide { guide.choose(method) } }
    public mutating func choose(_ moment: WeightMoment) { if step == .guide { guide.choose(moment) } }
    public mutating func enter() { if step == .guide { go(.readings) } }
    public mutating func write(_ field: WeightField, _ raw: String) {
        guard step == .readings, second || !WeightTicket.second.fields.contains(field), raw != (values[field] ?? "")
        else { return }
        // Never accept the prefix of an overlong paste as a weight.
        values[field] = raw.isEmpty ? nil : raw.utf16.count > 32 ? "…" : raw
        confirmed = false
        revision = UUID()
    }
    public mutating func use(_ field: WeightField) throws(WeightProblem) {
        guard step == .readings, let amount = sources[field] else { throw .init(.changedReadings) }
        guard values[field] == nil else { throw .init(.clearFirst, field) }
        write(field, WeightNumber.digits(amount))
    }
    public mutating func reweigh(_ add: Bool) {
        guard step == .readings, second != add else { return }
        if !add { for field in WeightTicket.second.fields { values[field] = nil } }
        second = add
        confirmed = false
        revision = UUID()
    }
    public mutating func confirmPairs(_ on: Bool) {
        guard step == .readings else { return }
        confirmed = on
        revision = UUID()
    }
    public mutating func read(_ lines: [String], for ticket: WeightTicket, revision: UUID) throws(WeightProblem) {
        guard step == .readings, self.revision == revision, ticket == .first || second else {
            throw .init(.changedReadings)
        }
        confirmed = false
        self.revision = UUID()
        guard lines.count == 1, let fields = WeightNumber.readLines(lines[0]) else { throw .init(.unusable) }
        for (source, key) in zip(WeightTicket.first.fields, ticket.fields) { candidates[key] = fields[source] }
        target = ticket
        go(.lines)
    }
    public mutating func select(_ field: WeightField, _ on: Bool) {
        guard step == .lines, candidates[field] != nil, values[field] == nil else { return }
        if on { chosen.insert(field) } else { chosen.remove(field) }
    }
    public mutating func apply() throws(WeightProblem) {
        guard step == .lines, !chosen.isEmpty else { throw .init(.chooseNumber) }
        guard let target,
            chosen.allSatisfy({ target.fields.contains($0) && values[$0] == nil && candidates[$0] != nil })
        else { throw .init(.changedReadings) }
        for field in chosen { if let n = candidates[field] { values[field] = WeightNumber.digits(n) } }
        go(.readings)
    }
    public mutating func compare() throws(WeightProblem) {
        guard step == .readings else { throw .init(.reviewFirst) }
        result = try WeightComparison(values, second: second, confirmed: confirmed)
        go(.result)
    }
    public mutating func reviewQuestion() {
        if step == .guide || step == .result { go(.question) }
    }
    public mutating func includeFigures(_ on: Bool) {
        guard step == .question, result != nil, include != on else { return }
        include = on
        permission = nil
    }
    public mutating func reviewNote() {
        if step == .result && canKeep {
            noteID = UUID()
            go(.note)
        }
    }
    public mutating func approve(_ on: Bool) { permission = on ? preview : nil }
    public mutating func suspend() {
        permission = nil
        revision = UUID()
        if step == .lines { go(.readings) }
    }
    public mutating func restart() {
        guard step != .stale && step != .saved else { return }
        let base = basis
        self = WeightSession(spanish: spanish)
        basis = base
    }
    public mutating func close() {
        self = WeightSession(spanish: spanish)
        step = .stale
    }
    public mutating func saved() {
        guard step == .note, approved else { return }
        self = WeightSession(spanish: spanish)
        step = .saved
    }

    private func current(_ board: MoveBoard?, owner: UUID?) -> Bool {
        if step == .stale || step == .saved { return false }
        if let basis { return basis.matches(board, owner: owner) }
        return board == nil && owner == nil
    }
    public mutating func observe(_ board: MoveBoard?, owner: UUID?) {
        if step != .saved && !current(board, owner: owner) { close() }
    }
    public func question(in board: MoveBoard?, owner: UUID?) throws(WeightProblem) -> String {
        guard current(board, owner: owner) else { throw .init(.stale) }
        guard step == .question, approved, let permission else { throw .init(.reviewFirst) }
        return permission
    }
    public func note(in board: MoveBoard?, owner: UUID?) throws(WeightProblem) -> WeightNote {
        guard let basis, current(board, owner: owner) else { throw .init(.stale) }
        guard step == .note, approved, let permission else { throw .init(.reviewFirst) }
        return .init(basis, command: noteID, detail: permission)
    }
}
