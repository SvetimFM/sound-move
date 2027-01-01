import Foundation

/// A private, temporary review for one rental home. There is no event,
/// household binding, stable identifier, free-text note or deadline here.
public struct DepositReview: Equatable, Sendable {
    public typealias Word = DepositWords.Phrase
    public static let maximum = 20

    public struct Line: Identifiable, Equatable, Sendable {
        public let id = UUID()
        public var kind: Word
        public var value: String
        public init(kind: Word = .rowChoose, value: String = "") {
            self.kind = kind
            self.value = value
        }
    }
    public var place: Word = .elsewhere
    public var kind: Word = .unsure
    public var statement: Word = .unknownPaper
    public var returned: Word = .unknownReturn
    public var checklist: Word = .checkUnknown
    public var paid = ""
    public var written = ""
    public var amount = ""
    public var lines = [Line()]
    public var complete = false

    public init() {}

    public var paperKnown: Bool { kind == .refundable && (statement == .clearPaper || statement == .breakdown) }
    public var itemized: Bool { kind == .refundable && statement == .breakdown }

    public var dirty: Bool {
        !paid.isEmpty || !written.isEmpty || !amount.isEmpty || complete || lines.count != 1
            || lines.contains { !$0.value.isEmpty || $0.kind != .rowChoose } || returned != .unknownReturn
            || statement != .unknownPaper || checklist != .checkUnknown
    }

    /// US currency with a second ungrouped decimal-comma option. Neither
    /// a pasted newline nor unusual separators should turn into dollars.
    public static func cents(_ input: String, positive: Bool = false) -> Int? {
        guard input.utf8.count <= 36,
            input.utf8.allSatisfy({ (48...57).contains($0) || [32, 36, 44, 46].contains($0) })
        else { return nil }
        var raw = input.trimmingCharacters(in: .whitespaces)
        if raw.range(of: #"^\$?[0-9]{1,7},[0-9]{1,2}$"#, options: .regularExpression) != nil {
            raw = raw.replacingOccurrences(of: ",", with: ".")
        }
        guard let money = try? MoveMoney.parse(raw), !positive || money.amountCents > 0 else { return nil }
        return money.amountCents
    }

    public struct Problem: Equatable, Sendable {
        public let field: String
        public let message: Word
    }

    public struct Figure: Equatable, Sendable {
        public let key: Word
        public let cents: Int
    }

    public struct Difference: Equatable, Sendable {
        public let key: Word
        public let detail: Word
        public let cents: Int

        init(_ caption: Word, _ actual: Int, _ expected: Int, less: Word, more: Word, equal: Word) {
            key = caption
            detail = actual < expected ? less : actual > expected ? more : equal
            cents = abs(actual - expected)
        }
    }

    public struct Analysis: Equatable, Sendable {
        public let errors: [Problem]
        public let repeated: [Int]
        public let report: Report?
        public func error(for field: String) -> Word? { errors.first { $0.field == field }?.message }
    }

    public struct Report: Equatable, Sendable {
        public let opening: Word
        public let amounts: [Figure]
        public let differences: [Difference]
        public let notes: [Word]
        public let questions: [Word]
        public let guidance: [Word]
        public let sources: [Word]
        public let contacts: [Word]

        /// Build from checked figures and reviewed templates only. This
        /// never includes the rental location, phone numbers or raw input.
        public func request(_ words: DepositWords, include: Bool = false) -> String {
            var parts = [words(opening)]
            if include && !amounts.isEmpty {
                let rows = amounts.map { "\(words($0.key)) · \(MoveMoney.usd($0.cents))" }
                parts.append(([words(.letterNumbers)] + rows).joined(separator: "\n"))
            }
            parts.append(questions.map { "• \(words($0))" }.joined(separator: "\n"))
            parts.append(words(.letterEnd))
            return parts.joined(separator: "\n\n")
        }
    }

    public func analyze() -> Analysis {
        let refundable = kind == .refundable
        guard DepositWords.places.contains(place), DepositWords.kinds.contains(kind),
            !refundable
                || (DepositWords.statements.contains(statement) && DepositWords.returns.contains(returned)
                    && DepositWords.checks.contains(checklist))
        else {
            return Analysis(errors: [Problem(field: "kind", message: .fix)], repeated: [], report: nil)
        }

        var errors = [Problem]()
        var repeated = Set<Int>()
        var reasons = Set<Word>()
        func number(_ key: String, _ value: String, required: Bool = false, positive: Bool = true) -> Int? {
            if !required && value.utf8.allSatisfy({ $0 == 32 }) { return nil }
            let result = Self.cents(value, positive: positive)
            if result == nil { errors.append(Problem(field: key, message: positive ? .positive : .nonnegative)) }
            return result
        }
        let deposit = refundable ? number("paid", paid) : nil
        let printed = paperKnown ? number("written", written, positive: false) : nil
        let received: Int?
        if refundable, returned == .received {
            received = number("amount", amount, required: true)
        } else {
            received = refundable && returned == .nothing ? 0 : nil
        }
        var total = 0
        if itemized {
            if lines.isEmpty {
                errors.append(.init(field: "lines", message: .noRows))
            } else if lines.count > Self.maximum {
                errors.append(.init(field: "lines", message: .rowLimit))
            } else {
                var first = [String: Int]()
                for (index, line) in lines.enumerated() {
                    let known = DepositWords.charges.contains(line.kind) && line.kind != .rowChoose
                    if !known { errors.append(.init(field: "kind-\(index)", message: .addNeeded)) }
                    guard let value = number("value-\(index)", line.value, required: true), known else { continue }
                    reasons.insert(line.kind)
                    total += value
                    let match = "\(line.kind.rawValue)/\(value)"
                    if let found = first[match] {
                        repeated.insert(found)
                        repeated.insert(index + 1)
                    } else {
                        first[match] = index + 1
                    }
                }
                if !complete { errors.append(.init(field: "complete", message: .checkRows)) }
            }
        }
        let report =
            errors.isEmpty
            ? details(
                deposit: deposit, total: paperKnown ? total : nil, printed: printed, received: received,
                reasons: reasons, duplicate: !repeated.isEmpty) : nil
        return Analysis(errors: errors, repeated: repeated.sorted(), report: report)
    }

    private func details(deposit: Int?, total: Int?, printed: Int?, received: Int?, reasons: Set<Word>, duplicate: Bool)
        -> Report
    {
        var amounts = [Figure]()
        var differences = [Difference]()
        var notes = [Word]()
        var questions = [Word]()
        var guidance = [Word]()
        var sources = [Word]()
        var contacts = [Word]()
        let refundable = kind == .refundable
        let balance = deposit.flatMap { d in total.map { d - $0 } }
        let over = (balance ?? 0) < 0
        let remainder = over ? nil : balance
        let values: [(Word, Int?)] = [
            (.paid, deposit), (.amountTotal, total), (.remains, remainder), (.refundPrinted, printed),
            (.refundReceived, received),
        ]
        for (key, n) in values {
            if let n { amounts.append(.init(key: key, cents: n)) }
        }

        if refundable {
            if over { notes.append(.over) }
            if let remainder, let printed {
                differences.append(
                    .init(
                        .compareWritten, printed, remainder, less: .statedLess, more: .statedMore, equal: .statedEqual))
            }
            if let received, let printed {
                differences.append(
                    .init(.compareReceived, received, printed, less: .gotLess, more: .gotMore, equal: .gotEqual))
            } else if let remainder, let received {
                differences.append(
                    .init(
                        .compareDirect, received, remainder, less: .directLess, more: .directMore, equal: .directEqual))
            }
            if !paperKnown { notes.append(statement == .mixed ? .separate : .noCalculation) }
            if deposit == nil { notes.append(.missingDeposit) }
            if paperKnown && printed == nil { notes.append(.noPaperTotal) }
            if received == nil { notes.append(.waitReturn) }
            notes.append(.limits)
        } else {
            notes.append(kind == .alternative ? .alternativeNote : kind == .different ? .differentNote : .unsureNote)
        }

        func has(_ kinds: Word...) -> Bool { !reasons.isDisjoint(with: kinds) }
        let damage = has(.damage, .staff, .carpet)
        if !refundable {
            questions.append(kind == .alternative ? .askFee : .askKind)
        } else {
            if deposit == nil { questions.append(.askPaid) }
            if !paperKnown || printed == nil { questions.append(.askPaper) }
            if statement == .mixed || over { questions.append(.askSeparate) }
            if checklist != .checkYes && (damage || !paperKnown) { questions.append(.askCopy) }
            if has(.damage, .staff) { questions.append(.askDamage) }
            if has(.carpet) { questions.append(.askCarpet) }
            if has(.staff) { questions.append(.askStaff) }
            if has(.rent) { questions.append(.askRent) }
            if has(.utility) { questions.append(.askUtility) }
            if has(.another) { questions.append(.askAnother) }
            if duplicate { questions.append(.askRepeat) }
            if differences.contains(where: { $0.key == .compareWritten && $0.cents > 0 }) { questions.append(.askMath) }
            if differences.contains(where: { $0.key != .compareWritten && $0.cents > 0 }) {
                questions.append(.askReturn)
            }
            if statement == .missing || returned == .nothing { questions.append(.askMail) }
            if questions.isEmpty || received == nil { questions.append(.askStatus) }
        }

        if place == .elsewhere {
            guidance.append(.unknownLaw)
        } else {
            guidance.append(.waScope)
            if refundable {
                guidance.append(contentsOf: [.waTime, .waMail])
                sources.append(.returnLaw)
                if damage { guidance.append(.waDamage) }
                if has(.carpet) { guidance.append(.waCarpet) }
                if has(.staff) { guidance.append(.waStaff) }
                if has(.rent, .utility, .another) { guidance.append(.waOther) }
                if damage || !paperKnown {
                    if checklist == .checkNever {
                        guidance.append(.waSigned)
                    } else if checklist != .checkYes {
                        guidance.append(.waCopy)
                    }
                    sources.append(.checklistLaw)
                }
            } else {
                if kind == .alternative {
                    guidance.append(.waFee)
                } else {
                    guidance.append(.waTerms)
                    sources.append(.writtenLaw)
                }
                if kind != .different { sources.append(.feeLaw) }
            }
            if place == .seattle { contacts.append(.seattleHelp) }
            if place == .seattle || place == .county { contacts.append(.localHelp) }
            contacts.append(.waHelp)
        }
        guidance.append(contentsOf: [.keep, .safe])
        return Report(
            opening: refundable ? .letterStart : .letterPayment, amounts: amounts, differences: differences,
            notes: notes, questions: questions, guidance: guidance, sources: sources, contacts: contacts)
    }
}
