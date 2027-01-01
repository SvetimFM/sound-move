import Foundation
import HomerContracts

/// Temporary USD worksheet. No household ID, document, quote or payment.
public struct ChargeIssue: Error, Equatable, Sendable {
    public let message: ChargeWords.Phrase
    init(_ message: ChargeWords.Phrase) { self.message = message }
}

public enum ChargeRole: String, CaseIterable, Sendable {
    case open, charge, credit, total, deposit, omit

    public var title: ChargeWords.Phrase {
        switch self {
        case .open: .open
        case .charge: .charge
        case .credit: .credit
        case .total: .total
        case .deposit: .deposit
        case .omit: .omit
        }
    }
    public var service: Bool { self == .charge || self == .credit }
    public static let choices: [Self] = [.charge, .credit, .total, .deposit]
}

public struct ChargeSource: Equatable, Sendable {
    public let number: Int
    public let excerpt: String?
    public let note: ChargeWords.Phrase
}

public struct ChargeLine: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let source: ChargeSource?
    public let role: ChargeRole
    public let label: String
    public let amount: Money?
    public let edited: Bool
    let previous: ChargeRole?
    public var canRestore: Bool { role == .omit && previous != nil }
    public var formatted: String? { amount.map(CommitPolicy.formatMoney) }
    init(
        id: UUID = UUID(), source: ChargeSource?, role: ChargeRole, label: String = "",
        amount: Money? = nil, edited: Bool = false, previous: ChargeRole? = nil
    ) {
        self.id = id
        self.source = source
        self.role = role
        self.label = label
        self.amount = amount
        self.edited = edited
        self.previous = previous
    }
}

public struct ChargeEdit: Sendable, Equatable, Identifiable {
    /// Two openings of the same unchanged row still have distinct input bindings.
    public let id: UUID
    fileprivate let base: UUID
    public let original: ChargeLine?
    public var role: ChargeRole
    public var label: String
    public var price: String

    fileprivate init(base: UUID, line: ChargeLine?, id: UUID = UUID()) {
        self.id = id
        self.base = base
        original = line
        role = line?.role == .omit ? .open : (line?.role ?? .charge)
        label = line?.label ?? ""
        price = line?.amount.map { MoveMoney.input(.init(amountCents: abs($0.amountCents), currency: "USD")) } ?? ""
    }
    public var changed: Bool { self != Self(base: base, line: original, id: id) }

    private func checked() throws -> ChargeLine {
        guard ChargeRole.choices.contains(role) else { throw ChargeIssue(.direction) }
        guard let parsed = QuoteNumbers.inputMoney(price, signed: true) else { throw ChargeIssue(.amount) }
        let cents = parsed.amountCents
        if role == .credit {
            guard cents != 0, !price.contains("+") else { throw ChargeIssue(.direction) }
        } else if cents < 0 {
            throw ChargeIssue(.direction)
        }
        if role.service {
            guard ChargeReader.validLabel(label) else { throw ChargeIssue(.label) }
            let lower = QuoteNumbers.compact(label).lowercased()
            if QuoteNumberPatterns.conditionalService.numericTest(lower) { throw ChargeIssue(.ambiguous) }
            if ChargeReader.separate(lower) { throw ChargeIssue(.separateLabel) }
            if role != .credit && ChargeReader.adjustment(lower) { throw ChargeIssue(.creditLabel) }
        }
        let money = Money(amountCents: role == .credit ? -abs(cents) : cents, currency: "USD")
        return ChargeLine(
            id: original?.id ?? UUID(), source: original?.source, role: role,
            label: role.service ? QuoteNumbers.compact(label) : "", amount: money, edited: true)
    }
    public var preview: Result<Money, ChargeIssue>? {
        guard !price.isEmpty, ChargeRole.choices.contains(role) else { return nil }
        do {
            guard let value = try checked().amount else { return nil }
            return .success(value)
        } catch { return .failure(error as? ChargeIssue ?? .init(.amount)) }
    }
    fileprivate func entry() throws -> ChargeLine { try checked() }
}

/// Indexes in this single revision. A matching description merits a
/// second look even when the amounts differ. Don't silently deduplicate.
public struct ChargeAudit: Sendable, Equatable {
    public let total: Money?
    public let deposit: Money?
    public let included: Int
    public let left: Int
    public let repeated: Set<UUID>
    public let unresolved: Set<UUID>
    public let competing: Set<UUID>
    public let flagged: Set<UUID>
    public var empty: Bool { included == 0 && total == nil && deposit == nil }
    init(_ lines: [ChargeLine]) {
        let totals = lines.filter { $0.role == .total }
        let deposits = lines.filter { $0.role == .deposit }
        total = totals.count == 1 ? totals[0].amount : nil
        deposit = deposits.count == 1 ? deposits[0].amount : nil
        var conflict = Set<UUID>()
        if totals.count > 1 { conflict.formUnion(totals.map(\.id)) }
        if deposits.count > 1 { conflict.formUnion(deposits.map(\.id)) }
        competing = conflict
        unresolved = conflict.union(lines.filter { $0.role == .open }.map(\.id))
        left = lines.filter { $0.role == .omit }.count
        let items = lines.filter { $0.role.service }
        included = items.count
        let services = Dictionary(grouping: items) { QuoteNumbers.serviceName($0.label) }
        repeated = Set(services.values.filter { $0.count > 1 }.flatMap { $0.map(\.id) })
        flagged = repeated.union(unresolved)
    }
}

/// The result deliberately contains no text or references to the worksheet.
public struct ChargeComparison: Sendable, Equatable {
    public let total: Money?
    public let deposit: Money?
    public let charges: Money
    public let credits: Money
    public let sum: Money?
    public let difference: Money?
    public let count: Int
    public let left: Int
    public let example: Bool

    public var depositAbove: Bool {
        guard let total, let deposit else { return false }
        return deposit.amountCents > total.amountCents
    }
    public var negative: Bool { (sum?.amountCents ?? 0) < 0 }
    public func summary(_ words: ChargeWords) -> String {
        if sum == nil { return words(.noSum) }
        guard let gap = difference else { return words(.noTotal) }
        if gap.amountCents == 0 { return words(.match) }
        let magnitude = Money(amountCents: abs(gap.amountCents), currency: "USD")
        return words(gap.amountCents > 0 ? .higher : .lower) + " " + CommitPolicy.formatMoney(magnitude) + "."
    }
    public var question: ChargeWords.Phrase {
        guard let gap = difference else { return .handQuestion }
        return gap.amountCents == 0 ? .sameQuestion : .gapQuestion
    }

    fileprivate init(sheet: ChargeSheet) {
        let audit = sheet.audit
        total = audit.total
        deposit = audit.deposit
        count = audit.included
        left = audit.left
        example = sheet.example
        // At most 500 lines of 999,999,999 cents fit exactly in Int on
        // every supported device. Credits are positive in the breakdown.
        var positive = 0
        var negative = 0
        for row in sheet.lines {
            guard let amount = row.amount?.amountCents else { continue }
            if row.role == .charge { positive += amount }
            if row.role == .credit { negative -= amount }
        }
        charges = .init(amountCents: positive, currency: "USD")
        credits = .init(amountCents: negative, currency: "USD")
        let net = positive - negative
        sum = count == 0 ? nil : .init(amountCents: net, currency: "USD")
        if let total, count > 0 {
            difference = .init(amountCents: total.amountCents - net, currency: "USD")
        } else {
            difference = nil
        }
    }
}

public struct ChargeSheet: Equatable, Sendable {
    static let limit = 500
    public let revision: UUID
    public let lines: [ChargeLine]
    public let ignored: Int
    public let example: Bool
    public let audit: ChargeAudit

    public init() { self.init(lines: [], ignored: 0, example: false) }
    init(lines: [ChargeLine], ignored: Int, example: Bool) {
        revision = UUID()
        self.lines = lines
        self.ignored = ignored
        self.example = example
        audit = ChargeAudit(lines)
    }
    public static func read(_ text: String) throws -> Self { try ChargeReader.read(text, example: false) }
    public static func practice(spanish: Bool) throws -> Self {
        let words = ChargeWords(spanish: spanish)
        return try ChargeReader.read(
            ChargeWords.example.map(words.callAsFunction).joined(separator: "\n"), example: true)
    }

    public func adding() -> ChargeEdit { .init(base: revision, line: nil) }
    public func editing(_ id: UUID) throws -> ChargeEdit {
        guard let line = lines.first(where: { $0.id == id }), !line.canRestore else { throw ChargeIssue(.changed) }
        return ChargeEdit(base: revision, line: line)
    }
    public func applying(_ edit: ChargeEdit) throws -> Self {
        guard edit.base == revision else { throw ChargeIssue(.changed) }
        let checked = try edit.entry()
        var updated = lines
        if let old = edit.original {
            guard let i = lines.firstIndex(of: old) else { throw ChargeIssue(.changed) }
            updated[i] = checked
        } else {
            updated.append(checked)
        }
        guard updated.count <= (Self.limit + 2) * 2, updated.lazy.filter({ $0.role.service }).count <= Self.limit
        else { throw ChargeIssue(.tooMany) }
        return .init(lines: updated, ignored: ignored, example: example)
    }

    /// A manual row can be removed. A source row remains visible, even
    /// after exclusion, and undo restores the last correction verbatim.
    public func changingInclusion(_ id: UUID, revision expected: UUID, include: Bool) throws -> Self {
        guard expected == revision, let index = lines.firstIndex(where: { $0.id == id }) else {
            throw ChargeIssue(.changed)
        }
        let old = lines[index]
        var updated = lines
        if include {
            guard let role = old.previous, old.role == .omit else { throw ChargeIssue(.changed) }
            if role.service && audit.included == Self.limit { throw ChargeIssue(.tooMany) }
            updated[index] = .init(
                id: old.id, source: old.source, role: role, label: old.label, amount: old.amount, edited: true)
        } else if old.role == .omit {
            throw ChargeIssue(.changed)
        } else if let source = old.source {
            updated[index] = .init(
                id: old.id, source: source, role: .omit, label: old.label, amount: old.amount,
                edited: true, previous: old.role)
        } else {
            updated.remove(at: index)
        }
        return .init(lines: updated, ignored: ignored, example: example)
    }

    public func compare(revision expected: UUID, reviewed: Bool, repeats: Bool) throws -> ChargeComparison {
        guard expected == revision else { throw ChargeIssue(.changed) }
        guard audit.unresolved.isEmpty else { throw ChargeIssue(.openLines) }
        guard !audit.empty else { throw ChargeIssue(.noPrices) }
        guard reviewed else { throw ChargeIssue(.confirm) }
        guard repeats || audit.repeated.isEmpty else { throw ChargeIssue(.duplicate) }
        return ChargeComparison(sheet: self)
    }
}
